#!/usr/bin/env python3
"""Privately back up, compare or explicitly restore optional GCU face sequences.

Backup and compare send only reads. Restore writes ID 10 through the existing
configuration channel and requires separate owner authorization. This source
tool is not part of the protected installed recovery package.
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
except ImportError:
    USBTimeoutError = TimeoutError

COMMAND = 0xB5
VERSION = 1
MAGIC = b"GCSQ"
PROFILE_COUNT = 4
SEQUENCE_LEN = 36
REPLY_LEN = 5 + SEQUENCE_LEN
BACKUP_LEN = len(MAGIC) + 1 + 4 + 2 + PROFILE_COUNT * REPLY_LEN + 32
PINNED_KIT_MANIFEST_SHA256 = "29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377"


def valid_sequence(data, profile, version=VERSION):
    if len(data) != SEQUENCE_LEN or profile not in range(PROFILE_COUNT):
        return False
    trigger, count = data[:2]
    if version not in (1, 2, 3, 4) or data[2] not in ((0,) if version == 1 else
                                                      (0, 2) if version == 2 else
                                                      (0, 2, 3) if version == 3 else (0, 2, 3, 4)) or \
            data[3] or count > 8:
        return False
    if count == 0:
        return trigger == 0 and data[2] == 0 and data[4:] == bytes(32)
    if profile == 0 or (trigger >= 10 if data[2] == 4 else
                        trigger & ~0x0F or
                        trigger.bit_count() != (1 if data[2] == 3 else 2)):
        return False
    total = 0
    for index in range(8):
        at = 4 + 4 * index
        mask, reserved = data[at:at + 2]
        duration = int.from_bytes(data[at + 2:at + 4], "little")
        if index < count:
            output = mask | (reserved << 8)
            if not 20 <= duration <= 500 or \
                    (data[2] == 0 and (mask & ~0x0F or reserved)) or \
                    (data[2] >= 2 and (output & ~0x0FFF or output & 0x30 == 0x30 or
                                       output & 0xC0 == 0xC0)):
                return False
            total += duration
        elif mask or reserved or duration:
            return False
    return total <= 2000


def parse_reply(reply, profile):
    if len(reply) != REPLY_LEN or reply[0] != COMMAND or reply[1] not in (1, 2, 3, 4) or \
            reply[2:5] != bytes((0, 0, profile)) or \
            not valid_sequence(reply[5:], profile, reply[1]):
        raise ValueError(f"Unsupported or invalid face sequence reply for profile {profile + 1}")
    return bytes(reply)


def receive(usb, operation, length, version=VERSION):
    end = time.monotonic() + 3
    for _ in range(64):
        if time.monotonic() >= end:
            break
        try:
            packet = bytes(usb.read())
        except (TimeoutError, USBTimeoutError):
            continue
        if len(packet) >= 3 and packet[:3] == bytes((COMMAND, version, operation)):
            if len(packet) < length:
                raise ValueError("Truncated face sequence reply")
            return packet[:length]
    raise ValueError("Face sequence extension did not answer; no restore is safe")


def probe_version(usb):
    for version in (4, 3, 2):
        usb.write(bytes((COMMAND, version, 0, 0)))
        end = time.monotonic() + 3
        while time.monotonic() < end:
            try:
                packet = bytes(usb.read())
            except (TimeoutError, USBTimeoutError):
                continue
            if len(packet) >= 5 and packet[0] == COMMAND and packet[2] == 0 and packet[4] == 0:
                if packet[1] != version:
                    raise ValueError("Unknown face-sequence capability reply version")
                if packet[3] == 0:
                    if len(packet) not in (REPLY_LEN, 64) or any(packet[REPLY_LEN:]):
                        raise ValueError("Invalid face-sequence capability padding")
                    parse_reply(packet[:REPLY_LEN], 0)
                    return version
                if packet[3] == 1:
                    break
                raise ValueError("Unknown face-sequence capability reply")
        else:
            raise ValueError("Face-sequence capability did not answer")
    return 1


def read_profile(usb, profile, version=VERSION):
    usb.write(bytes((COMMAND, version, 0, profile)))
    return parse_reply(receive(usb, 0, REPLY_LEN, version), profile)


def read_consistent(usb):
    version = probe_version(usb)
    first = tuple(read_profile(usb, profile, version) for profile in range(PROFILE_COUNT))
    if tuple(read_profile(usb, profile, version) for profile in range(PROFILE_COUNT)) != first:
        raise ValueError("Face sequences changed during read")
    return first


def make_backup(rp2040, esp32, replies):
    if len(replies) != PROFILE_COUNT:
        raise ValueError("Incomplete face sequence snapshot")
    version = replies[0][1]
    if version not in (1, 2, 3, 4) or any(reply[1] != version for reply in replies):
        raise ValueError("Mixed face-sequence protocol versions")
    body = MAGIC + bytes((version,)) + rp2040.to_bytes(4, "little") + esp32.to_bytes(2, "little") + \
           b"".join(parse_reply(reply, profile) for profile, reply in enumerate(replies))
    return body + hashlib.sha256(body).digest()


def verify_backup(data):
    if len(data) != BACKUP_LEN or not data.startswith(MAGIC) or data[4] not in (1, 2, 3, 4) or \
            hashlib.sha256(data[:-32]).digest() != data[-32:]:
        raise ValueError("Face sequence backup integrity check failed")
    replies = tuple(parse_reply(data[11 + REPLY_LEN * profile:
                                     11 + REPLY_LEN * (profile + 1)], profile)
                    for profile in range(PROFILE_COUNT))
    if any(reply[1] != data[4] for reply in replies):
        raise ValueError("Mixed face-sequence backup versions")
    return (int.from_bytes(data[5:9], "little"),
            int.from_bytes(data[9:11], "little"), replies)


def restore_settings(usb, expected):
    current = read_consistent(usb)
    version = current[0][1]
    if any(reply[1] != version for reply in expected):
        raise ValueError("Backup protocol version differs from controller; no write was made")
    changed = []
    for profile in range(PROFILE_COUNT):
        if current[profile] == expected[profile]:
            continue
        usb.write(bytes((COMMAND, version, 1, profile)) + expected[profile][5:])
        if receive(usb, 1, 5, version) != bytes((COMMAND, version, 1, 0, profile)):
            raise ValueError(f"Profile {profile + 1} write failed; compare before retrying")
        changed.append(profile)
        if read_profile(usb, profile, version) != expected[profile]:
            raise ValueError(f"Profile {profile + 1} readback failed; compare before retrying")
    if read_consistent(usb) != expected:
        raise ValueError("Final face sequence readback differs; compare before retrying")
    return changed


def private_path_allowed(path):
    checkout = Path(__file__).resolve().parent.parent
    path = Path(path).resolve()
    return not path.is_relative_to(checkout) or path.is_relative_to(checkout / "GCU-R4K-Local")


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
    parser.add_argument("--kit", type=Path)
    parser.add_argument("--expected-rp", type=lambda value: int(value, 0))
    parser.add_argument("--expected-radio", type=lambda value: int(value, 0))
    args = parser.parse_args()
    if args.action == "verify":
        rp, radio, _ = verify_backup(args.file.read_bytes())
        print(f"Private face sequence backup verified for RP2040 {rp}, ESP32 0x{radio:04X}")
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
            print(f"Private face sequence backup verified at {args.file}")
            return
        saved_rp, saved_radio, expected = verify_backup(args.file.read_bytes())
        if (saved_rp, saved_radio) != (rp, radio):
            raise ValueError("Backup belongs to a different firmware pair")
        if args.action == "compare":
            print("Face sequences match" if read_consistent(usb) == expected else
                  "Face sequences differ; no write was made")
            return
        print("This will persistently write optional face sequences to the GCU.")
        if input("Type RESTORE FACE SEQUENCES to authorize: ") != "RESTORE FACE SEQUENCES":
            raise ValueError("Canceled without a controller write")
        changed = restore_settings(usb, expected)
        print(f"Restored {len(changed)} profile(s) and verified immediate readback. "
              "Power-cycle and run compare to verify persistence.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f"Face sequences stopped: {error}")
