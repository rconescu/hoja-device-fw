#!/usr/bin/env python3
"""Plan, but never execute, a private GCU-R4K top-flash restoration.

Both files can contain calibration and pairing secrets. The JSON result exposes
only sector indexes and SHA-256 digests. No USB or flash-write code is present.
"""

import argparse
import hashlib
import json
from pathlib import Path
import re


TOP_OFFSET = 0xF0000
TOP_SIZE = 0x10000
SECTOR_SIZE = 4096
SHA = re.compile(r"[0-9a-f]{64}\Z")


def plan_restore(backup: bytes, current: bytes, expected_backup_sha256: str) -> dict:
    if len(backup) != TOP_SIZE or len(current) != TOP_SIZE:
        raise ValueError("Both private top-flash snapshots must be exactly 64 KiB")
    if not SHA.fullmatch(expected_backup_sha256) or \
            hashlib.sha256(backup).hexdigest() != expected_backup_sha256:
        raise ValueError("Private backup SHA-256 failed")
    sectors = []
    for index in range(TOP_SIZE // SECTOR_SIZE):
        start = index * SECTOR_SIZE
        before = current[start:start + SECTOR_SIZE]
        after = backup[start:start + SECTOR_SIZE]
        if before != after:
            sectors.append({"index": index, "flash_offset": TOP_OFFSET + start,
                            "current_sha256": hashlib.sha256(before).hexdigest(),
                            "backup_sha256": hashlib.sha256(after).hexdigest()})
    return {"schema": 1, "hardware": "GCU-R4K", "region_offset": TOP_OFFSET,
            "region_size": TOP_SIZE, "backup_sha256": expected_backup_sha256,
            "current_sha256": hashlib.sha256(current).hexdigest(),
            "sectors_to_restore": sectors, "writes_enabled": False}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--backup", type=Path, required=True)
    parser.add_argument("--backup-sha256", required=True)
    parser.add_argument("--current", type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(plan_restore(args.backup.read_bytes(), args.current.read_bytes(),
                                  args.backup_sha256), indent=2))


if __name__ == "__main__":
    main()
