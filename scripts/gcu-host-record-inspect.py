#!/usr/bin/env python3
"""Inspect an offline GCU-R4K record-pool dump without disclosing pairing data.

Input is the 48 KiB pool at RP2040 flash offset 0xF0000. This tool never opens
USB or writes flash. Keep the input dump private: it may contain pairing keys.
"""

import argparse
import json
from pathlib import Path
import struct
import zlib


POOL_OFFSET = 0xF0000
POOL_SIZE = 0xC000
SECTOR_SIZE = 4096
HEADER = struct.Struct("<IHHIII")
MAGIC = 0x43455248
HOST_ID = 5
HOST_MAGIC = 0x54534F48
HOST_LENGTH = 120


def has_host_record_header(top: bytes) -> bool:
    """Conservatively flag an ID 5 header or host payload, even if torn."""
    if len(top) == 0x10000:
        top = top[:POOL_SIZE]
    if len(top) != POOL_SIZE:
        raise ValueError("Expected a 48 KiB pool or the full 64 KiB private top area")
    for sector in range(POOL_SIZE // SECTOR_SIZE):
        part = top[sector * SECTOR_SIZE:(sector + 1) * SECTOR_SIZE]
        _, record_id, *_ = HEADER.unpack_from(part)
        payload_magic = struct.unpack_from("<I", part, HEADER.size)[0]
        if record_id == HOST_ID or payload_magic == HOST_MAGIC:
            return True
    return False


def optional_ids_at_risk(top: bytes, target_record_id_count: int) -> list[int]:
    """Report opaque optional ID fields an older target could treat as free."""
    if len(top) == 0x10000:
        top = top[:POOL_SIZE]
    if len(top) != POOL_SIZE or type(target_record_id_count) is not int or \
            target_record_id_count not in (9, 10, 11):
        raise ValueError("Invalid private record pool or target ID capacity")
    found = set()
    for sector in range(POOL_SIZE // SECTOR_SIZE):
        record_id = struct.unpack_from("<H", top, sector * SECTOR_SIZE + 4)[0]
        if record_id in (9, 10) and record_id >= target_record_id_count:
            found.add(record_id)
    return sorted(found)


def inspect_pool(pool: bytes) -> dict:
    if len(pool) == 0x10000:
        pool = pool[:POOL_SIZE]  # The final four sectors hold other private settings and bonds.
    if len(pool) != POOL_SIZE:
        raise ValueError("Expected a 48 KiB pool or the full 64 KiB private top area")
    latest = None
    for sector in range(POOL_SIZE // SECTOR_SIZE):
        part = pool[sector * SECTOR_SIZE:(sector + 1) * SECTOR_SIZE]
        magic, record_id, _, sequence, length, checksum = HEADER.unpack_from(part)
        if magic != MAGIC or record_id != HOST_ID or length > SECTOR_SIZE - HEADER.size:
            continue
        payload = part[HEADER.size:HEADER.size + length]
        if zlib.crc32(payload) != checksum:
            continue
        if latest is None or sequence > latest[0]:
            latest = sequence, sector, payload
    if latest is None:
        return {"host_record": "absent"}
    sequence, sector, payload = latest
    result = {"host_record": "invalid", "sector": sector, "sequence": sequence}
    if len(payload) != HOST_LENGTH:
        return result
    magic, version, count, selected = struct.unpack_from("<IHBB", payload)
    if magic != HOST_MAGIC or version != 1 or count > 4 or \
            (selected != 0xFF and selected >= count):
        return result
    addresses = set()
    for index in range(count):
        host = payload[8 + 28 * index:8 + 28 * (index + 1)]
        address, key = bytes(host[:6]), bytes(host[6:22])
        console_type, wake, profile, priority, confirmation, reserved = host[22:28]
        if address in addresses or address in (bytes(6), bytes([0xFF]) * 6) or \
                key in (bytes(16), bytes([0xFF]) * 16) or \
                console_type > 2 or wake > 2 or profile >= 4 or priority >= 4 or \
                confirmation > 3 or reserved != 0 or \
                (console_type == 0) != (confirmation == 0) or \
                (wake != 0 and wake != console_type):
            return result
        addresses.add(address)
    return {"host_record": "valid", "sector": sector, "sequence": sequence,
            "host_count": count, "manual_selection": selected != 0xFF}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pool_dump", type=Path,
                        help="Private raw bytes from flash offset 0xF0000, length 0xC000 or 0x10000")
    args = parser.parse_args()
    print(json.dumps(inspect_pool(args.pool_dump.read_bytes()), sort_keys=True))


if __name__ == "__main__":
    main()
