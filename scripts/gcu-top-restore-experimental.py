#!/usr/bin/env python3
"""Owner-attended experimental RP2040 private top-area restore entry point.

This is separately packaged with pinned utilities, not enabled by the normal
installer. ROM reads and writes have not been qualified on the GCU-R4K. Keep
the installer hosts-v1 gate closed until physical restoration is verified.
"""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import stat
import sys


TOP_SIZE = 0x10000
SHA256 = re.compile(r"[0-9a-f]{64}\Z")


def _sibling(filename, name):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(filename))
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def _private_backup(path, expected_sha256):
    path = Path(path)
    checkout = Path(__file__).resolve().parent.parent
    resolved = path.resolve()
    if path.is_symlink() or not path.is_file() or not SHA256.fullmatch(expected_sha256):
        raise ValueError("Expected a regular private backup and lowercase SHA-256")
    if resolved.is_relative_to(checkout) and not resolved.is_relative_to(checkout / "GCU-R4K-Local"):
        raise ValueError("Private backup must stay outside public source directories")
    if stat.S_IMODE(path.stat().st_mode) & 0o077:
        raise ValueError("Private backup must be readable only by its owner (chmod 600)")
    backup = path.read_bytes()
    if len(backup) != TOP_SIZE or hashlib.sha256(backup).hexdigest() != expected_sha256:
        raise ValueError("Private backup failed 64 KiB size or SHA-256 verification")
    return backup


def _backup_digest(path, supplied):
    sidecar = Path(str(path) + ".sha256")
    recorded = None
    if sidecar.exists() or sidecar.is_symlink():
        if sidecar.is_symlink() or not sidecar.is_file() or \
                stat.S_IMODE(sidecar.stat().st_mode) & 0o077:
            raise ValueError("Private backup checksum must be an owner-only regular file")
        text = sidecar.read_text(encoding="ascii")
        if not text.endswith("\n") or not SHA256.fullmatch(text[:-1]):
            raise ValueError("Private backup checksum file is malformed")
        recorded = text[:-1]
    if supplied is not None and not SHA256.fullmatch(supplied):
        raise ValueError("Expected a lowercase SHA-256")
    if supplied is not None and recorded is not None and supplied != recorded:
        raise ValueError("Supplied SHA-256 differs from the private backup checksum file")
    if supplied is None and recorded is None:
        raise ValueError("Provide --backup-sha256 or the private .sha256 file")
    return supplied or recorded


def restore(args, *, backend_factory=None, prompt=input):
    if not args.execute_private_restore:
        raise ValueError("Explicit --execute-private-restore is required")
    expected_sha256 = _backup_digest(args.backup, args.backup_sha256)
    backup = _private_backup(args.backup, expected_sha256)
    identity = _sibling("gcu-top-backup-identity.py", "gcu_top_backup_identity")
    flash_id = identity.read_receipt(args.backup, expected_sha256)
    if flash_id is None:
        raise ValueError("A device-bound private flash-ID receipt is required for restoration")
    if args.bus < 0 or not args.ports or any(port < 0 for port in args.ports):
        raise ValueError("Use the recorded nonnegative USB bus and port path")
    if prompt("Confirm this board is your GCU-R4K. Type GCU-R4K: ").strip() != "GCU-R4K":
        raise ValueError("Owner did not confirm the board identity")
    if backend_factory is None:
        backend_factory = _sibling("gcu-picotool-top-backend.py", "gcu_picotool_backend").PicotoolTopBackend
    backend = backend_factory(args.picotool, args.picotool_sha256, args.libusb,
                              args.libusb_sha256, args.bus, args.ports, volume=args.volume,
                              ask=prompt)
    backend.verify_rom()
    if backend.read_flash_id() != flash_id:
        raise ValueError("Private backup belongs to a different flash device")
    backend.require_flash_id(flash_id)
    sequence = _sibling("gcu-top-restore-sequence.py", "gcu_top_restore_sequence")
    return sequence.restore_top(backup, expected_sha256, backend)


def stale_trial(args, *, backend_factory=None, prompt=input):
    """Exercise one non-current record sector, then restore its exact bytes."""
    if not args.execute_stale_trial:
        raise ValueError("Explicit --execute-stale-trial is required")
    expected_sha256 = _backup_digest(args.backup, args.backup_sha256)
    backup = _private_backup(args.backup, expected_sha256)
    identity = _sibling("gcu-top-backup-identity.py", "gcu_top_trial_identity")
    flash_id = identity.read_receipt(args.backup, expected_sha256)
    if flash_id is None:
        raise ValueError("A device-bound private flash-ID receipt is required for the trial")
    if args.bus < 0 or not args.ports or any(port < 0 for port in args.ports):
        raise ValueError("Use the recorded nonnegative USB bus and port path")
    if prompt("Confirm this board is your GCU-R4K. Type GCU-R4K: ").strip() != "GCU-R4K":
        raise ValueError("Owner did not confirm the board identity")
    if backend_factory is None:
        backend_factory = _sibling("gcu-picotool-top-backend.py", "gcu_picotool_trial").PicotoolTopBackend
    backend = backend_factory(args.picotool, args.picotool_sha256, args.libusb,
                              args.libusb_sha256, args.bus, args.ports, volume=args.volume,
                              ask=prompt)
    backend.verify_rom()
    if backend.read_flash_id() != flash_id:
        raise ValueError("Private backup belongs to a different flash device")
    backend.require_flash_id(flash_id)
    trial = _sibling("gcu-private-sector-trial.py", "gcu_private_sector_trial_entry")
    return trial.exercise_stale_sector_trial(backup, expected_sha256, backend)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--backup", type=Path, required=True)
    parser.add_argument("--backup-sha256",
                        help="Optional when an owner-only .sha256 file is beside the backup")
    parser.add_argument("--picotool", type=Path, required=True)
    parser.add_argument("--picotool-sha256", required=True)
    parser.add_argument("--libusb", type=Path, required=True)
    parser.add_argument("--libusb-sha256", required=True)
    parser.add_argument("--bus", type=int, required=True)
    parser.add_argument("--ports", type=int, nargs="+", required=True)
    parser.add_argument("--volume", type=Path, default=Path("/Volumes/RPI-RP2"))
    execution = parser.add_mutually_exclusive_group(required=True)
    execution.add_argument("--execute-private-restore", action="store_true")
    execution.add_argument("--execute-stale-trial", action="store_true")
    args = parser.parse_args()
    result = stale_trial(args) if args.execute_stale_trial else restore(args)
    print(json.dumps(result, sort_keys=True))
    print("Leave BOOTSEL and verify both firmware versions and calibration before normal use.")


if __name__ == "__main__":
    main()
