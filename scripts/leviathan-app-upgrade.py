#!/usr/bin/env python3
"""Plan or perform a guarded Mac app rename without changing user data.

The default is read-only. --install requires a typed confirmation. This tool
never reads or writes controller firmware, preferences, Keychain or backups.
"""

import argparse
import os
import plistlib
import shutil
import subprocess
import sys
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "apps/HojaConfig/.build/Leviathan.app"
BUNDLE_ID = "com.rconescu.gcuconfig.macos"


def bundle_id(app: Path) -> str | None:
    try:
        return plistlib.loads((app / "Contents/Info.plist").read_bytes()).get(
            "CFBundleIdentifier")
    except (OSError, ValueError):
        return None


def verify_app(app: Path) -> None:
    if bundle_id(app) != BUNDLE_ID:
        raise ValueError(f"Application identity mismatch: {app}")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)],
                   check=True, capture_output=True)
    if not (app / "Contents/Resources/Leviathan.icns").is_file():
        raise ValueError("Leviathan icon is missing")


def installed_matches(destination: Path) -> list[Path]:
    roots = {destination}
    standard = {Path("/Applications"), Path.home() / "Applications"}
    if destination in standard:
        roots |= standard
    matches = []
    for root in roots:
        if root.is_dir():
            matches.extend(app for app in root.glob("*.app")
                           if bundle_id(app) == BUNDLE_ID)
    return sorted(matches)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--destination", type=Path, default=Path.home() / "Applications")
    parser.add_argument("--install", action="store_true",
                        help="Ask for consent, then replace the matching app")
    args = parser.parse_args()
    destination = args.destination.expanduser().resolve()
    verify_app(SOURCE)
    matches = installed_matches(destination)
    if len(matches) > 1:
        raise ValueError(f"Two installed copies already share {BUNDLE_ID}: {matches}")
    if matches and matches[0].parent != destination:
        raise ValueError(f"Existing app is at {matches[0]}; use that directory as --destination")
    target = destination / "Leviathan.app"
    if target.exists() and target not in matches:
        raise ValueError(f"Another application already occupies {target}")
    old = matches[0] if matches else None
    print(f"Signed source: {SOURCE}\nBundle identity: {BUNDLE_ID}")
    print(f"Existing app: {old or 'none'}\nTarget: {target}")
    print("Preferences, permissions, Keychain and controller settings are untouched.")
    if not args.install:
        print("Plan only. Pass --install to request an application-only upgrade.")
        return
    if input("Type INSTALL LEVIATHAN to replace the application: ").strip() != \
            "INSTALL LEVIATHAN":
        raise ValueError("Canceled before installation")
    if installed_matches(destination) != matches:
        raise ValueError("Installed application changed during confirmation")
    destination.mkdir(parents=True, exist_ok=True)
    staging = destination / f".Leviathan-stage-{uuid.uuid4().hex}"
    staged = staging / "Leviathan.app"
    backup = destination / f".Leviathan-previous-{uuid.uuid4().hex}"
    moved_old = None
    try:
        staging.mkdir()
        subprocess.run(["ditto", str(SOURCE), str(staged)], check=True)
        verify_app(staged)
        if old:
            backup.mkdir()
            moved_old = backup / f"{old.stem}.previous"
            os.replace(old, moved_old)
        try:
            os.replace(staged, target)
            verify_app(target)
        except Exception:
            if target.exists():
                shutil.rmtree(target)
            if moved_old:
                os.replace(moved_old, old)
            raise
        if moved_old:
            archive = backup.with_suffix(".zip")
            try:
                subprocess.run(["ditto", "-c", "-k", "--sequesterRsrc",
                                "--keepParent", str(moved_old), str(archive)], check=True)
                shutil.rmtree(backup)
                print(f"Previous app archived outside Launchpad: {archive}")
            except Exception:
                print(f"Previous app retained outside Launchpad: {moved_old}", file=sys.stderr)
        print(f"Installed {target}; original app identity and data locations are preserved")
    finally:
        if staging.exists():
            shutil.rmtree(staging)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Leviathan application upgrade stopped: {error}", file=sys.stderr)
        sys.exit(1)
