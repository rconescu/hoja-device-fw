"""Synthetic ROM pool images for the private host-record inspector."""

import importlib.util
from pathlib import Path
import struct
import unittest
import zlib


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-host-record-inspect.py"
SPEC = importlib.util.spec_from_file_location("gcu_host_inspect", SOURCE)
INSPECT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(INSPECT)


def host_payload(count=1):
    payload = bytearray(INSPECT.HOST_LENGTH)
    struct.pack_into("<IHBB", payload, 0, INSPECT.HOST_MAGIC, 1, count, 0xFF)
    for index in range(count):
        at = 8 + 28 * index
        payload[at:at + 6] = bytes([1 + index, 2, 3, 4, 5, 6])
        payload[at + 6:at + 22] = bytes(range(1, 17))
        payload[at + 22:at + 28] = bytes([0, 0, index, index, 0, 0])
    return payload


def put(pool, sector, sequence, payload, *, crc_valid=True):
    at = sector * INSPECT.SECTOR_SIZE
    checksum = zlib.crc32(payload) ^ (0 if crc_valid else 1)
    INSPECT.HEADER.pack_into(pool, at, INSPECT.MAGIC, INSPECT.HOST_ID,
                             0xFFFF, sequence, len(payload), checksum)
    pool[at + INSPECT.HEADER.size:at + INSPECT.HEADER.size + len(payload)] = payload


class HostPoolTests(unittest.TestCase):
    def test_opaque_optional_ids_survive_target_capacity_check(self):
        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        for sector, record_id in ((0, 9), (1, 10)):
            INSPECT.HEADER.pack_into(pool, sector * INSPECT.SECTOR_SIZE,
                                     INSPECT.MAGIC ^ 1, record_id, 0xFFFF, 1, 0, 0)
        self.assertEqual(INSPECT.optional_ids_at_risk(pool, 9), [9, 10])
        self.assertEqual(INSPECT.optional_ids_at_risk(pool, 10), [10])
        self.assertEqual(INSPECT.optional_ids_at_risk(pool, 11), [])
        self.assertEqual(INSPECT.optional_ids_at_risk(pool + bytes(0x4000), 9), [9, 10])
        with self.assertRaises(ValueError):
            INSPECT.optional_ids_at_risk(pool, True)

    def test_absent_torn_and_newest_whole_record(self):
        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        self.assertEqual(INSPECT.inspect_pool(pool), {"host_record": "absent"})
        put(pool, 1, 4, host_payload(2))
        put(pool, 2, 5, host_payload(1), crc_valid=False)
        self.assertTrue(INSPECT.has_host_record_header(pool))
        result = INSPECT.inspect_pool(pool)
        self.assertEqual(result, {"host_record": "valid", "sector": 1,
                                  "sequence": 4, "host_count": 2,
                                  "manual_selection": False})
        self.assertNotIn("address", str(result))
        self.assertNotIn("key", str(result))
        full_top = pool + bytes([0xA5] * 0x4000)
        self.assertEqual(INSPECT.inspect_pool(full_top), result)

    def test_torn_host_header_is_visible_to_transition_guard(self):
        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        self.assertFalse(INSPECT.has_host_record_header(pool))
        put(pool, 2, 5, host_payload(1), crc_valid=False)
        self.assertEqual(INSPECT.inspect_pool(pool), {"host_record": "absent"})
        self.assertTrue(INSPECT.has_host_record_header(pool))

    def test_damaged_header_cannot_hide_private_host_payload(self):
        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        put(pool, 2, 5, host_payload(1))
        at = 2 * INSPECT.SECTOR_SIZE
        pool[at] ^= 1  # Header magic no longer validates.
        self.assertEqual(INSPECT.inspect_pool(pool), {"host_record": "absent"})
        self.assertTrue(INSPECT.has_host_record_header(pool))

        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        INSPECT.HEADER.pack_into(pool, at, INSPECT.MAGIC, 8, 0xFFFF, 1, 1, 0)
        pool[at + INSPECT.HEADER.size] = 0xA5
        self.assertFalse(INSPECT.has_host_record_header(pool))

        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        put(pool, 2, 5, host_payload(1))
        pool[at + 4] ^= 1  # Record ID no longer validates, payload still identifies it.
        self.assertEqual(INSPECT.inspect_pool(pool), {"host_record": "absent"})
        self.assertTrue(INSPECT.has_host_record_header(pool))

    def test_newest_crc_whole_but_invalid_payload_blocks_old_record(self):
        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        put(pool, 0, 4, host_payload())
        invalid = host_payload()
        invalid[8 + 22] = 2  # Type set without any confirmation.
        put(pool, 1, 5, invalid)
        self.assertEqual(INSPECT.inspect_pool(pool)["host_record"], "invalid")

    def test_rejects_duplicate_address_and_wrong_dump_size(self):
        pool = bytearray([0xFF] * INSPECT.POOL_SIZE)
        invalid = host_payload(2)
        invalid[8 + 28:8 + 34] = invalid[8:14]
        put(pool, 0, 1, invalid)
        self.assertEqual(INSPECT.inspect_pool(pool)["host_record"], "invalid")
        with self.assertRaisesRegex(ValueError, "48 KiB"):
            INSPECT.inspect_pool(pool[:-1])


if __name__ == "__main__":
    unittest.main()
