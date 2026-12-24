#!/usr/bin/env python3
"""Read-only capture, integrity check and comparison of all GCU 1 WebUSB settings.

Use the standalone recovery kit's bundled Python and keep output private. The
capture contains Classic pairing fields, calibration and the active profile's
settings. Other stored profiles and the native Switch 2 bond in record ID 6
are separate records and are not captured by WebUSB block reads.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import sys
from datetime import datetime, timezone


SIZES = (64, 256, 1024, 256, 64, 32, 8, 64, 2048)
RP2040_VERSION = 1798120003
ESP32_VERSION = 0xB005


def recovery_imports(kit):
    if not (kit / "tools/calibration.py").is_file():
        raise ValueError("Standalone recovery kit tools were not found")
    sys.path.insert(0, str(kit / "tools"))
    from calibration import READ_CONFIG, READ_STATIC, StockUSB, read_block
    return READ_CONFIG, READ_STATIC, StockUSB, read_block


def read_current(kit):
    read_config, read_static, stock_usb, read_block = recovery_imports(kit)
    with stock_usb(("GCU 1",)) as pad:
        identity = read_block(pad, read_static, 0, 802)
        rp = int.from_bytes(identity[704:708], "little")
        if identity[:16].split(b"\0", 1)[0] != b"GCU 1" or rp != RP2040_VERSION:
            raise ValueError("Expected GCU 1 build 1798120003")
        radio = int.from_bytes(read_block(pad, read_static, 6, 63)[25:27], "little")
        if radio != ESP32_VERSION:
            raise ValueError("Expected ESP32 bridge 0xB005")
        def read_all():
            return [read_block(pad, read_config, index, size)
                    for index, size in enumerate(SIZES)]
        first = read_all()
        if first != read_all():
            raise ValueError("Configuration changed between two reads; retry while inputs are idle")
    if any(len(data) != size for data, size in zip(first, SIZES)):
        raise ValueError("Unexpected WebUSB configuration size")
    if first[1][0] != 0x15 or first[2][0] != 0x13 or first[5][0] != 0x14:
        raise ValueError("Unexpected hover, analog or IMU configuration version")
    return first


def write_exclusive(path, data):
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "wb") as output:
        output.write(data)
        output.flush()
        os.fsync(output.fileno())


def verify(directory):
    if directory.is_symlink() or not directory.is_dir():
        raise ValueError("Private snapshot directory is missing or a symlink")
    manifest_path = directory / "manifest.json"
    if manifest_path.is_symlink():
        raise ValueError("Private manifest is a symlink")
    manifest = json.loads(manifest_path.read_text())
    if manifest.get("schema") != 1 or manifest.get("rp2040") != RP2040_VERSION or \
            manifest.get("esp32") != ESP32_VERSION or manifest.get("sizes") != list(SIZES):
        raise ValueError("Unexpected snapshot manifest")
    hashes = manifest.get("sha256")
    if not isinstance(hashes, list) or len(hashes) != len(SIZES):
        raise ValueError("Snapshot checksum list is incomplete")
    blocks = []
    for index, size in enumerate(SIZES):
        path = directory / f"block-{index}.bin"
        if path.is_symlink():
            raise ValueError(f"Snapshot block {index} is a symlink")
        data = path.read_bytes()
        if len(data) != size or hashlib.sha256(data).hexdigest() != hashes[index]:
            raise ValueError(f"Snapshot block {index} failed integrity verification")
        blocks.append(data)
    return blocks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("capture", "verify", "compare"))
    parser.add_argument("directory", type=Path)
    parser.add_argument("--kit", type=Path,
                        default=Path(__file__).resolve().parent.parent / "GCU-R4K-Local/GCU-R4K-Recovery")
    args = parser.parse_args()
    if args.action == "capture":
        blocks = read_current(args.kit)
        args.directory.mkdir(mode=0o700)
        for index, data in enumerate(blocks):
            write_exclusive(args.directory / f"block-{index}.bin", data)
        manifest = {
            "schema": 1,
            "captured_utc": datetime.now(timezone.utc).isoformat(),
            "rp2040": RP2040_VERSION,
            "esp32": ESP32_VERSION,
            "sizes": list(SIZES),
            "sha256": [hashlib.sha256(data).hexdigest() for data in blocks],
            "note": "Private active WebUSB configuration; excludes inactive profiles and native record ID 6. Never publish.",
        }
        write_exclusive(args.directory / "manifest.json",
                        (json.dumps(manifest, indent=2) + "\n").encode())
        if verify(args.directory) != blocks:
            raise ValueError("Snapshot verification failed")
        print("Private full-configuration snapshot captured and verified:", args.directory)
    elif args.action == "verify":
        verify(args.directory)
        print("Private full-configuration snapshot integrity verified:", args.directory)
    else:
        expected = verify(args.directory)
        current = read_current(args.kit)
        different = [index for index, (a, b) in enumerate(zip(expected, current)) if a != b]
        print("Different configuration blocks:", different or "none")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, json.JSONDecodeError) as error:
        sys.exit(str(error))
