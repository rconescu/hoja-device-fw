#!/usr/bin/env python3
"""Interactive, offline front door for the existing GCU-R4K pair installer.

This helper selects named pairs and runs the verified package installer in
plan-only mode first. An owner must type UPDATE before the installer's separate
ROM preflight and processor-specific confirmations can begin.
"""

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys


PAIR_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]{0,63}\Z")


def names_from_manifest(package):
    manifest = package / "compatibility.json"
    if manifest.is_symlink() or not manifest.is_file() or manifest.stat().st_size > 256 * 1024:
        raise ValueError("Missing or invalid compatibility manifest")
    data = json.loads(manifest.read_text())
    pairs = data.get("pairs")
    if data.get("hardware") != "GCU-R4K" or not isinstance(pairs, list) or \
            not 2 <= len(pairs) <= 16:
        raise ValueError("This package has no selectable GCU-R4K firmware pairs")
    names = [pair.get("name") if isinstance(pair, dict) else None for pair in pairs]
    if any(not isinstance(name, str) or not PAIR_NAME.fullmatch(name) for name in names) or \
            len(set(names)) != len(names):
        raise ValueError("Firmware pair names are invalid or duplicated")
    return names


def choose(label, names):
    print(f"\n{label}:")
    for index, name in enumerate(names, 1):
        print(f"  {index}. {name}")
    answer = input("Enter a number, or press Return to cancel: ").strip()
    if not answer:
        raise ValueError("Canceled before installation")
    if not answer.isdecimal() or not 1 <= int(answer) <= len(names):
        raise ValueError("Choose a listed firmware pair number")
    return names[int(answer) - 1]


def run_installer(package, source, target, backup=None, *, reinstall=False):
    launcher = package / "Installer.command"
    if launcher.is_symlink() or not launcher.is_file():
        raise ValueError("The packaged installer is missing")
    command = ["/bin/zsh", str(launcher), "--from-pair", source, "--to-pair", target]
    if reinstall:
        command.append("--reinstall")
    if backup is not None:
        command.extend(("--private-backup", str(backup), "--execute"))
    return subprocess.run(command, check=False).returncode


def private_backup_path():
    answer = input("New private backup folder (absolute path, outside public Git): ").strip()
    if not answer:
        raise ValueError("Canceled before installation")
    destination = Path(answer).expanduser()
    if not destination.is_absolute() or destination.exists() or \
            destination.parent.is_symlink() or not destination.parent.is_dir():
        raise ValueError("Choose a new folder name in an existing private directory")
    return destination


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", required=True, type=Path)
    args = parser.parse_args(argv)
    package = args.package
    if package.is_symlink() or not package.is_dir():
        raise ValueError("Missing offline enhancement package")
    names = names_from_manifest(package)
    print("GCU-R4K guided update. Keep the standalone recovery kit available.")
    source = choose("Currently installed firmware pair", names)
    target = choose("Firmware pair to install", names)
    reinstall = source == target
    if reinstall and input("Type REINSTALL to plan a deliberate rewrite of both processors, "
                           "or press Return to cancel: ").strip() != "REINSTALL":
        raise ValueError("Canceled before a same-pair reinstall plan")
    print(f"\nChecking {source} -> {target} without writing either processor...", flush=True)
    if run_installer(package, source, target, reinstall=reinstall):
        raise ValueError("The installer rejected this pair or package; no update started")
    if input("\nType UPDATE to begin guided recovery checks and installation, "
             "or press Return to stop: ").strip() != "UPDATE":
        print("Stopped after the read-only plan. No controller operation requested.")
        return
    backup = private_backup_path()
    print("The installer will verify both ROM routes before requesting separate "
          "write authorization for each processor.", flush=True)
    if run_installer(package, source, target, backup, reinstall=reinstall):
        raise ValueError("The guided installer stopped; consult its last stage and the recovery kit")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, json.JSONDecodeError, EOFError) as error:
        sys.exit(f"Guided update stopped: {error}")
