#!/usr/bin/env python3
"""Prepare or run one passive Mac scan for the GCU's wake beacon.

The snapshot is a private identity reference, not a live firmware check.
Only private input equality and validity are reported;
the bond key and addresses are never printed or copied into this repository.
The scanner does not connect to the controller or send a USB command.
"""

import argparse
import hashlib
import json
from pathlib import Path
import stat
import subprocess
import sys


EXPECTED_SIZES = (64, 256, 1024, 256, 64, 32, 8, 64, 2048)
REFERENCE_RP2040_VERSIONS = (1798120004, 1798360005)


def private_file(path: Path, size: int) -> bytes:
    mode = path.lstat().st_mode
    if not stat.S_ISREG(mode) or mode & 0o077:
        raise ValueError("A private input is linked, not a regular file, or not owner-only")
    data = path.read_bytes()
    if len(data) != size:
        raise ValueError("A private input has the wrong size")
    return data


def checked_host(snapshot: Path, bond_path: Path) -> bytes:
    if snapshot.is_symlink() or not snapshot.is_dir() or snapshot.stat().st_mode & 0o077:
        raise ValueError("Snapshot folder must be private and owner-only")
    # The manifest is bounded separately because its JSON size is not fixed.
    manifest_path = snapshot / "manifest.json"
    mode = manifest_path.lstat().st_mode
    if not stat.S_ISREG(mode) or mode & 0o077 or manifest_path.stat().st_size > 4096:
        raise ValueError("Snapshot manifest must be owner-only and bounded")
    manifest = json.loads(manifest_path.read_text())
    if set(manifest) != {"schema", "rp2040", "esp32", "sizes", "sha256"} or \
            manifest["schema"] != 1 or manifest["rp2040"] not in REFERENCE_RP2040_VERSIONS or \
            manifest["esp32"] != 0xB005 or manifest["sizes"] != list(EXPECTED_SIZES) or \
            not isinstance(manifest["sha256"], list) or len(manifest["sha256"]) != 9:
        raise ValueError("Snapshot is not a qualified GCU identity reference")
    blocks = [private_file(snapshot / f"block-{index}.bin", size)
              for index, size in enumerate(EXPECTED_SIZES)]
    if any(hashlib.sha256(block).hexdigest() != digest
           for block, digest in zip(blocks, manifest["sha256"])):
        raise ValueError("Snapshot block failed integrity verification")
    config = blocks[0]
    bond = private_file(bond_path, 28)
    own = bytearray(config[2:8])
    own[5] = (own[5] + 2) & 0xFF
    host = config[24:30]
    if config[0] != 0x14 or config[2:8] in (bytes(6), bytes([255]) * 6) or \
            host in (bytes(6), bytes([255]) * 6) or \
            bond[:6] != own or bond[6:12] != host or \
            bond[12:] in (bytes(16), bytes([255]) * 16):
        raise ValueError("Private native reference does not match this GCU and Classic host")
    return host


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", required=True, type=Path)
    parser.add_argument("--bond", required=True, type=Path)
    parser.add_argument("--app", required=True, type=Path,
                        help="Signed GC Ultimate BLE Check.app bundle")
    parser.add_argument("--scan", action="store_true", help="Run one 180-second passive scan")
    args = parser.parse_args()
    checked_host(args.snapshot, args.bond)
    app = args.app
    executable = app / "Contents/MacOS/GC Ultimate BLE Check"
    if app.is_symlink() or not app.is_dir() or executable.is_symlink() or not executable.is_file():
        raise ValueError("Signed scanner app is missing or linked")
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", str(app)], check=True,
                   stdout=subprocess.DEVNULL)
    print("Private reference identity and host match; signed passive scanner verified.", flush=True)
    print("This does not verify the controller's currently installed firmware or pairing record.", flush=True)
    if not args.scan:
        print("Preparation only. No Bluetooth scan or controller operation requested.")
        return 0
    try:
        result = subprocess.run([str(executable), "--native-wake-scan-file", str(args.bond)],
                                timeout=190, check=False)
    except subprocess.TimeoutExpired:
        print("Scanner exceeded its 190-second bound; result inconclusive.")
        return 4
    return result.returncode


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, json.JSONDecodeError, subprocess.CalledProcessError) as error:
        sys.exit(f"Wake scan stopped: {type(error).__name__}. No controller operation requested.")
