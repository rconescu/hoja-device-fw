#!/usr/bin/env python3
"""Interactive, offline front door for the read-only GCU-R4K pair planner.

The unified installer's execution gate is closed. This helper must not offer
an UPDATE prompt or imply that selecting a pair can write firmware.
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


def run_installer(package, source, target, *, reinstall=False):
    launcher = package / "Installer.command"
    if launcher.is_symlink() or not launcher.is_file():
        raise ValueError("The packaged installer is missing")
    command = ["/bin/zsh", str(launcher), "--from-pair", source, "--to-pair", target]
    if reinstall:
        command.append("--reinstall")
    return subprocess.run(command, check=False).returncode


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", required=True, type=Path)
    args = parser.parse_args(argv)
    package = args.package
    if package.is_symlink() or not package.is_dir():
        raise ValueError("Missing offline enhancement package")
    names = names_from_manifest(package)
    print("GCU-R4K firmware pair planner. No controller operation is available here.")
    source = choose("Currently installed firmware pair", names)
    target = choose("Firmware pair to install", names)
    reinstall = source == target
    if reinstall and input("Type REINSTALL to plan a deliberate rewrite of both processors, "
                           "or press Return to cancel: ").strip() != "REINSTALL":
        raise ValueError("Canceled before a same-pair reinstall plan")
    print(f"\nChecking {source} -> {target} without writing either processor...", flush=True)
    if run_installer(package, source, target, reinstall=reinstall):
        raise ValueError("The installer rejected this pair or package; no update started")
    print("Stopped after the read-only plan. No controller operation requested. "
          "Unified installation remains gated.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, json.JSONDecodeError, EOFError) as error:
        sys.exit(f"Guided update stopped: {error}")
