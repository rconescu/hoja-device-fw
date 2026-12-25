#!/usr/bin/env python3
"""Privately back up, compare or explicitly restore optional GCU RGB rules.

Backup and compare send read requests only. Restore writes persistent settings
and requires separate owner authorization. This helper is source-only until an
RGB-enabled firmware pair has been qualified for installation.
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


COMMAND = 0xB4
VERSION = 1
MAX_RULES = 12
MAGIC = b"GCRB\x01"
MAGIC_V2 = b"GCRB\x02"
DEFAULT_THRESHOLD = 20
PINNED_KIT_MANIFEST_SHA256 = "29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377"


def valid_rule(rule):
    if len(rule) != 16:
        return False
    required = int.from_bytes(rule[0:4], "little")
    forbidden = int.from_bytes(rule[4:8], "little")
    color = int.from_bytes(rule[8:12], "little")
    group, _, profiles, reserved = rule[12:16]
    return ((required | forbidden) & ~0x7FF) == 0 and not required & forbidden and \
           color <= 0xFFFFFF and (group < 32 or group == 0xFF) and \
           0 < profiles <= 0x0F and reserved == 0


def valid_rules(rules):
    if len(rules) > MAX_RULES or not all(valid_rule(rule) for rule in rules):
        raise ValueError("Invalid RGB rule set")
    return tuple(bytes(rule) for rule in rules)


def receive(usb, operation, length, index=None):
    end = time.monotonic() + 3
    for _ in range(64):
        if time.monotonic() >= end:
            break
        try:
            packet = bytes(usb.read())
        except (TimeoutError, USBTimeoutError):
            continue
        if len(packet) < 5 or packet[:3] != bytes((COMMAND, VERSION, operation)):
            continue
        if index is not None and packet[4] != index:
            continue
        if packet[3] != 0:
            raise ValueError(f"RGB operation {operation} failed with status {packet[3]}")
        if len(packet) < length:
            raise ValueError("Truncated RGB reply")
        return packet[:length]
    raise ValueError("RGB extension did not answer; do not restore settings")


def read_rules(usb):
    usb.write(bytes((COMMAND, VERSION, 0)))
    count = receive(usb, 0, 5)[4]
    if count > MAX_RULES:
        raise ValueError("Invalid RGB rule count")
    rules = []
    for index in range(count):
        usb.write(bytes((COMMAND, VERSION, 1, index)))
        rules.append(receive(usb, 1, 21, index)[5:21])
    return valid_rules(rules)


def read_consistent(usb):
    first = read_rules(usb)
    if first != read_rules(usb):
        raise ValueError("RGB rules changed during read")
    return first


def valid_threshold(threshold):
    if type(threshold) is not int or not 5 <= threshold <= 50:
        raise ValueError("RGB lighting threshold must be 5 through 50 percent")
    return threshold


def read_settings(usb):
    rules = read_rules(usb)
    usb.write(bytes((COMMAND, VERSION, 5)))
    threshold = valid_threshold(receive(usb, 5, 5)[4])
    return threshold, rules


def read_settings_consistent(usb):
    first = read_settings(usb)
    if first != read_settings(usb):
        raise ValueError("RGB settings changed during read")
    return first


def make_backup(rp2040, esp32, rules):
    rules = valid_rules(rules)
    body = MAGIC + rp2040.to_bytes(4, "little") + esp32.to_bytes(2, "little") + \
           bytes((len(rules),)) + b"".join(rules)
    return body + hashlib.sha256(body).digest()


def verify_backup(data):
    if len(data) < 44 or not data.startswith(MAGIC) or \
            hashlib.sha256(data[:-32]).digest() != data[-32:]:
        raise ValueError("RGB backup integrity check failed")
    count = data[11]
    if count > MAX_RULES or len(data) != 44 + count * 16:
        raise ValueError("RGB backup length or count is invalid")
    rules = [data[12 + 16 * index:28 + 16 * index] for index in range(count)]
    return (int.from_bytes(data[5:9], "little"),
            int.from_bytes(data[9:11], "little"), valid_rules(rules))


def make_backup_v2(rp2040, esp32, settings):
    threshold, rules = settings
    rules = valid_rules(rules)
    body = MAGIC_V2 + rp2040.to_bytes(4, "little") + esp32.to_bytes(2, "little") + \
           bytes((len(rules), valid_threshold(threshold))) + b"".join(rules)
    return body + hashlib.sha256(body).digest()


def verify_backup_v2(data):
    if len(data) < 45 or not data.startswith(MAGIC_V2) or \
            hashlib.sha256(data[:-32]).digest() != data[-32:]:
        raise ValueError("RGB v2 backup integrity check failed")
    count = data[11]
    if count > MAX_RULES or len(data) != 45 + count * 16:
        raise ValueError("RGB v2 backup length or count is invalid")
    rules = [data[13 + 16 * index:29 + 16 * index] for index in range(count)]
    return (int.from_bytes(data[5:9], "little"),
            int.from_bytes(data[9:11], "little"),
            (valid_threshold(data[12]), valid_rules(rules)))


def verify_any_backup(data):
    if data.startswith(MAGIC_V2):
        return verify_backup_v2(data)
    rp, radio, rules = verify_backup(data)
    return rp, radio, (DEFAULT_THRESHOLD, rules)


def restore_rules(usb, expected):
    expected = valid_rules(expected)
    current = list(read_consistent(usb))
    changed = 0
    # Replace shared positions, append missing rules, then delete excess from
    # the tail. Every step has immediate readback and can be retried safely.
    for index, rule in enumerate(expected):
        if index < len(current) and current[index] == rule:
            continue
        usb.write(bytes((COMMAND, VERSION, 2, index)) + rule)
        receive(usb, 2, 5, index)
        if index == len(current):
            current.append(rule)
        else:
            current[index] = rule
        if read_consistent(usb) != tuple(current):
            raise ValueError("RGB write readback failed; compare before retrying")
        changed += 1
    while len(current) > len(expected):
        index = len(current) - 1
        usb.write(bytes((COMMAND, VERSION, 3, index)))
        receive(usb, 3, 5, index)
        current.pop()
        if read_consistent(usb) != tuple(current):
            raise ValueError("RGB delete readback failed; compare before retrying")
        changed += 1
    if read_consistent(usb) != expected:
        raise ValueError("Final RGB readback differs; compare before retrying")
    return changed


def restore_settings(usb, expected):
    threshold, rules = expected
    threshold = valid_threshold(threshold)
    current_threshold, _ = read_settings_consistent(usb)
    changed = restore_rules(usb, rules)
    if current_threshold != threshold:
        usb.write(bytes((COMMAND, VERSION, 6, threshold)))
        receive(usb, 6, 5, threshold)
        changed += 1
    if read_settings_consistent(usb) != (threshold, valid_rules(rules)):
        raise ValueError("RGB settings readback failed; compare before retrying")
    return changed


def private_path_allowed(path):
    checkout = Path(__file__).resolve().parent.parent
    path = path.resolve()
    return not path.is_relative_to(checkout) or \
           path.is_relative_to(checkout / "GCU-R4K-Local")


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
        verify_any_backup(path.read_bytes())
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
    parser.add_argument("--legacy-rules-only", action="store_true",
                        help="create a v1 backup for a rules-only firmware without threshold command")
    args = parser.parse_args()
    if args.legacy_rules_only and args.action != "backup":
        parser.error("--legacy-rules-only applies only to backup")
    if args.action == "verify":
        rp, radio, settings = verify_any_backup(args.file.read_bytes())
        print(f"Private RGB backup verified for RP2040 {rp}, ESP32 0x{radio:04X}: "
              f"{len(settings[1])} rules, lighting threshold {settings[0]}%")
        return
    if not args.kit or args.expected_rp is None or args.expected_radio is None:
        parser.error("device actions need --kit, --expected-rp and --expected-radio")
    reader = verified_kit_reader(args.kit)
    spec = importlib.util.spec_from_file_location("gcu_calibration", reader)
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
            data = make_backup(rp, radio, read_consistent(usb)) if args.legacy_rules_only else \
                make_backup_v2(rp, radio, read_settings_consistent(usb))
            write_private(args.file, data)
            print(f"Private RGB backup verified at {args.file}")
            return
        archive = args.file.read_bytes()
        saved_rp, saved_radio, expected = verify_any_backup(archive)
        if (saved_rp, saved_radio) != (rp, radio):
            raise ValueError("Backup belongs to a different firmware pair")
        if args.action == "compare":
            current = read_consistent(usb) if archive.startswith(MAGIC) else \
                read_settings_consistent(usb)
            target = expected[1] if archive.startswith(MAGIC) else expected
            print("RGB settings match" if current == target else
                  "RGB settings differ; no write was made")
            return
        print("This will persistently write optional RGB rules to the GCU.")
        if input("Type RESTORE RGB RULES to authorize: ") != "RESTORE RGB RULES":
            raise ValueError("Canceled without a controller write")
        changed = restore_rules(usb, expected[1]) if archive.startswith(MAGIC) else \
            restore_settings(usb, expected)
        print(f"Restored {changed} rule change(s) and verified immediate readback. "
              "Power-cycle and run compare to verify persistence.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f"RGB settings stopped: {error}")
