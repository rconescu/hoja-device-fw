#!/usr/bin/env python3
"""Privately back up, compare or explicitly restore optional GCU turbo settings.

The backup/compare paths send only read requests. Restore sends persistent
configuration writes and must never be used without separate owner approval.
This source tool is not part of the protected installed recovery package.
"""

import argparse
import hashlib
import importlib.util
import os
from pathlib import Path
import sys
import time

try:
    from usb.core import USBTimeoutError
except ImportError:  # Pure offline tests do not need PyUSB.
    USBTimeoutError = TimeoutError


COMMAND = 0xB3
VERSION = 1
MAGIC = b"GCTB\x01"
BACKUP_LEN = len(MAGIC) + 4 + 2 + 20 + 32
PINNED_KIT_MANIFEST_SHA256 = "29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377"


def valid_setting(profile, mask, duty, period):
    if profile not in range(4) or mask & 0xE0 or (profile == 0 and mask) or \
            (mask & 0x10 and not mask & 0x0F):
        return False
    return (duty == 0 and period == 0) if mask == 0 else \
           (40 <= period <= 250 and 25 <= duty <= 75)


def parse_reply(reply):
    if len(reply) != 20 or reply[:4] != bytes((COMMAND, VERSION, 0, 0)):
        raise ValueError("Unsupported or incomplete turbo settings reply")
    for profile in range(4):
        at = 4 + 4 * profile
        if not valid_setting(profile, reply[at], reply[at + 1],
                             int.from_bytes(reply[at + 2:at + 4], "little")):
            raise ValueError("Invalid turbo setting in controller reply")
    return bytes(reply)


def receive(usb, operation, length):
    end = time.monotonic() + 3
    for _ in range(64):
        if time.monotonic() >= end:
            break
        try:
            packet = bytes(usb.read())
        except (TimeoutError, USBTimeoutError):
            continue
        # The WebUSB channel may also carry live input or manufacturer reports.
        if len(packet) >= 3 and packet[:3] == bytes((COMMAND, VERSION, operation)):
            if len(packet) < length:
                raise ValueError("Truncated turbo settings reply")
            return packet[:length]
    raise ValueError("Turbo extension did not answer; do not restore settings")


def read_settings(usb):
    usb.write(bytes((COMMAND, VERSION, 0)))
    return parse_reply(receive(usb, 0, 20))


def read_consistent(usb):
    first = read_settings(usb)
    if read_settings(usb) != first:
        raise ValueError("Turbo settings changed during read")
    return first


def make_backup(rp2040, esp32, reply):
    body = MAGIC + rp2040.to_bytes(4, "little") + esp32.to_bytes(2, "little") + \
           parse_reply(reply)
    return body + hashlib.sha256(body).digest()


def verify_backup(data):
    if len(data) != BACKUP_LEN or not data.startswith(MAGIC) or \
            hashlib.sha256(data[:-32]).digest() != data[-32:]:
        raise ValueError("Turbo backup integrity check failed")
    return (int.from_bytes(data[5:9], "little"),
            int.from_bytes(data[9:11], "little"), parse_reply(data[11:31]))


def restore_settings(usb, expected):
    current = read_consistent(usb)
    changed = []
    for profile in range(4):
        at = 4 + 4 * profile
        if current[at:at + 4] == expected[at:at + 4]:
            continue
        usb.write(bytes((COMMAND, VERSION, 1, profile)) + expected[at:at + 4])
        ack = receive(usb, 1, 5)
        if ack != bytes((COMMAND, VERSION, 1, 0, profile)):
            raise ValueError(f"Profile {profile + 1} write failed; compare before retrying")
        changed.append(profile)
        if read_settings(usb)[at:at + 4] != expected[at:at + 4]:
            raise ValueError(f"Profile {profile + 1} readback failed; compare before retrying")
    if read_consistent(usb) != expected:
        raise ValueError("Final turbo readback differs; compare before retrying")
    return changed


def private_path_allowed(path):
    checkout = Path(__file__).resolve().parent.parent
    path = path.resolve()
    owner_local = checkout / "GCU-R4K-Local"
    return not path.is_relative_to(checkout) or path.is_relative_to(owner_local)


def write_private(path, data):
    path = Path(path)
    if not private_path_allowed(path) or path.exists() or path.is_symlink() or \
            not path.parent.is_dir() or path.parent.is_symlink():
        raise ValueError("Choose a new private backup path outside the public checkout")
    descriptor = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    try:
        with os.fdopen(descriptor, "wb") as output:
            output.write(data)
            output.flush()
            os.fsync(output.fileno())
        verify_backup(path.read_bytes())
    except Exception:
        path.unlink(missing_ok=True)
        raise


def verified_kit_reader(kit, expected_manifest_sha256=PINNED_KIT_MANIFEST_SHA256):
    kit = Path(kit)
    manifest = kit / "SHA256SUMS"
    reader = kit / "tools/calibration.py"
    if kit.is_symlink() or manifest.is_symlink() or reader.is_symlink() or \
            not manifest.is_file() or not reader.is_file() or \
            hashlib.sha256(manifest.read_bytes()).hexdigest() != expected_manifest_sha256:
        raise ValueError("Recovery-kit manifest is missing or differs from the pinned kit")
    entries = [line.split("  ", 1)[0] for line in manifest.read_text().splitlines()
               if line.endswith("  tools/calibration.py")]
    if len(entries) != 1 or hashlib.sha256(reader.read_bytes()).hexdigest() != entries[0]:
        raise ValueError("Recovery-kit calibration reader failed integrity verification")
    return reader


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("verify", "backup", "compare", "restore"))
    parser.add_argument("file", type=Path)
    parser.add_argument("--kit", type=Path, help="Standalone recovery kit with tools/calibration.py")
    parser.add_argument("--expected-rp", type=lambda value: int(value, 0))
    parser.add_argument("--expected-radio", type=lambda value: int(value, 0))
    args = parser.parse_args()
    if args.action == "verify":
        rp, radio, _ = verify_backup(args.file.read_bytes())
        print(f"Private turbo backup verified for RP2040 {rp}, ESP32 0x{radio:04X}")
        return
    if not args.kit or args.expected_rp is None or args.expected_radio is None:
        parser.error("device actions need --kit, --expected-rp and --expected-radio")
    calibration = verified_kit_reader(args.kit)
    spec = importlib.util.spec_from_file_location("gcu_calibration", calibration)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    with module.StockUSB(("GCU 1",)) as usb:
        identity = module.read_block(usb, module.READ_STATIC, 0, 802)
        radio_data = module.read_block(usb, module.READ_STATIC, 6, 63)
        rp = int.from_bytes(identity[704:708], "little")
        radio = int.from_bytes(radio_data[25:27], "little")
        if identity[:16].split(b"\0", 1)[0] != b"GCU 1" or \
                (rp, radio) != (args.expected_rp, args.expected_radio):
            raise ValueError("Attached firmware pair differs from the selected pair")
        if args.action == "backup":
            write_private(args.file, make_backup(rp, radio, read_consistent(usb)))
            print(f"Private turbo backup verified at {args.file}")
            return
        saved_rp, saved_radio, expected = verify_backup(args.file.read_bytes())
        if (saved_rp, saved_radio) != (rp, radio):
            raise ValueError("Backup belongs to a different firmware pair")
        if args.action == "compare":
            print("Turbo settings match" if read_consistent(usb) == expected else
                  "Turbo settings differ; no write was made")
            return
        print("This will persistently write optional turbo settings to the GCU.")
        if input("Type RESTORE TURBO SETTINGS to authorize: ") != "RESTORE TURBO SETTINGS":
            raise ValueError("Canceled without a controller write")
        changed = restore_settings(usb, expected)
        print(f"Restored {len(changed)} profile(s) and verified immediate readback. "
              "Power-cycle and run compare to verify persistence.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f"Turbo settings stopped: {error}")
