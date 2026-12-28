#!/usr/bin/env python3
"""Private, device-bound receipt for an RP2040 top-flash backup.

The receipt prevents accidental cross-board restoration. It is not a
signature, and the flash ID probe is a RAM-only picotool operation rather
than an immutable-ROM READ. Do not put receipts or backup data in public Git.
"""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import stat
import sys


SHA256 = re.compile(r"[0-9a-f]{64}\Z")
FLASH_ID = re.compile(r"[0-9a-f]{16}\Z")
TOP_SIZE = 0x10000


def receipt_path(backup):
    return Path(str(backup) + ".identity.json")


def _valid_id(value):
    return isinstance(value, str) and FLASH_ID.fullmatch(value) and \
        value not in ("0" * 16, "f" * 16)


def _canonical(payload):
    return (json.dumps(payload, sort_keys=True, separators=(",", ":")) + "\n").encode("ascii")


def _checked_backup(backup, digest, checkout):
    backup = Path(backup)
    if backup.is_symlink() or not backup.is_file() or \
            stat.S_IMODE(backup.stat().st_mode) & 0o077 or \
            not isinstance(digest, str) or not SHA256.fullmatch(digest):
        raise ValueError("Expected an owner-only private backup and lowercase SHA-256")
    resolved = backup.resolve()
    if checkout is not None:
        checkout = Path(checkout).resolve()
        if resolved.is_relative_to(checkout) and not \
                resolved.is_relative_to(checkout / "GCU-R4K-Local"):
            raise ValueError("Private identity receipt must stay outside public source")
    if backup.stat().st_size != TOP_SIZE or \
            hashlib.sha256(backup.read_bytes()).hexdigest() != digest:
        raise ValueError("Private backup size or SHA-256 changed")
    return backup


def create_receipt(backup, digest, flash_id, checkout=None):
    backup = _checked_backup(backup, digest, checkout)
    if not _valid_id(flash_id):
        raise ValueError("Expected a usable lowercase 64-bit flash ID")
    path = receipt_path(backup)
    payload = {"schema": 1, "device": "GCU-R4K", "backup_sha256": digest,
               "flash_id": flash_id}
    encoded = _canonical(payload)
    descriptor = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    try:
        with os.fdopen(descriptor, "wb") as stream:
            if stream.write(encoded) != len(encoded):
                raise OSError("Private identity receipt was not fully written")
            stream.flush()
            os.fsync(stream.fileno())
        if path.read_bytes() != encoded:
            raise OSError("Private identity receipt failed disk readback")
    except BaseException:
        path.unlink(missing_ok=True)
        raise
    return path


def read_receipt(backup, digest):
    path = receipt_path(backup)
    if not path.exists() and not path.is_symlink():
        return None
    if path.is_symlink() or not path.is_file() or \
            stat.S_IMODE(path.stat().st_mode) & 0o077 or path.stat().st_size > 512:
        raise ValueError("Private identity receipt must be a small owner-only regular file")
    try:
        encoded = path.read_bytes()
        payload = json.loads(encoded)
    except (UnicodeDecodeError, json.JSONDecodeError, ValueError) as error:
        raise ValueError("Private identity receipt is malformed") from error
    if not isinstance(payload, dict) or set(payload) != \
            {"schema", "device", "backup_sha256", "flash_id"} or \
            type(payload["schema"]) is not int or payload["schema"] != 1 or \
            payload["device"] != "GCU-R4K" or \
            payload["backup_sha256"] != digest or not _valid_id(payload["flash_id"]) or \
            encoded != _canonical(payload):
        raise ValueError("Private identity receipt differs from the backup")
    return payload["flash_id"]


def _sibling(filename, name):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(filename))
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def bind(args, *, backend_factory=None, prompt=input):
    """Bind only a live, twice-matching ROM backup to the flash UID."""
    if not args.execute_ram_id_probe:
        raise ValueError("Explicit --execute-ram-id-probe is required")
    restore = _sibling("gcu-top-restore-experimental.py", "gcu_top_restore_for_binding")
    digest = restore._backup_digest(args.backup, args.backup_sha256)
    backup = restore._private_backup(args.backup, digest)
    if args.bus < 0 or not args.ports or any(port < 0 for port in args.ports):
        raise ValueError("Use the recorded nonnegative USB bus and port path")
    if receipt_path(args.backup).exists() or receipt_path(args.backup).is_symlink():
        raise ValueError("A private identity receipt already exists")
    if prompt("Confirm this board is your GCU-R4K. Type GCU-R4K: ").strip() != "GCU-R4K":
        raise ValueError("Owner did not confirm the board identity")
    if backend_factory is None:
        backend_factory = _sibling("gcu-picotool-top-backend.py", "gcu_picotool_binding").PicotoolTopBackend
    backend = backend_factory(args.picotool, args.picotool_sha256, args.libusb,
                              args.libusb_sha256, args.bus, args.ports, volume=args.volume,
                              ask=prompt)
    backend.verify_rom()
    if backend.read_top() != backup or backend.read_top() != backup:
        raise ValueError("Live ROM top area does not match the private backup twice")
    flash_id = backend.read_flash_id()
    # The RAM helper must return to the same ROM device and leave the backup intact.
    if backend.read_top() != backup:
        raise ValueError("Private top area changed after the RAM flash-ID probe")
    return create_receipt(args.backup, digest, flash_id,
                          checkout=Path(__file__).resolve().parent.parent)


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
    parser.add_argument("--execute-ram-id-probe", action="store_true")
    args = parser.parse_args()
    path = bind(args)
    print(f"Private backup identity receipt verified at {path}. No flash write requested.")


if __name__ == "__main__":
    main()
