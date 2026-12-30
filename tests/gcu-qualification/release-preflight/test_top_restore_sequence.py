"""Fault injection for the application-independent private restore sequence."""

import hashlib
import importlib.util
from pathlib import Path
import struct
import unittest
import zlib


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-top-restore-sequence.py"
SPEC = importlib.util.spec_from_file_location("gcu_top_restore_sequence", SOURCE)
SEQUENCE = importlib.util.module_from_spec(SPEC)
import sys
sys.modules[SPEC.name] = SEQUENCE
SPEC.loader.exec_module(SEQUENCE)

HOST_SOURCE = SOURCE.parent / "gcu-host-record-inspect.py"
HOST_SPEC = importlib.util.spec_from_file_location("gcu_host_record_inspect", HOST_SOURCE)
HOST_INSPECT = importlib.util.module_from_spec(HOST_SPEC)
sys.modules[HOST_SPEC.name] = HOST_INSPECT
HOST_SPEC.loader.exec_module(HOST_INSPECT)


class FakeRom:
    def __init__(self, contents, fail=None):
        self.contents = bytearray(contents)
        self.calls = []
        self.fail = fail

    def verify_rom(self):
        self.calls.append("rom")
        if self.fail == "rom":
            raise RuntimeError("wrong USB topology")

    def read_top(self):
        self.calls.append("top")
        result = bytes(self.contents)
        if self.fail == "changed-read" and self.calls.count("top") == 2:
            result = bytes([result[0] ^ 1]) + result[1:]
        return result

    def confirm_top_write(self, changed):
        self.calls.append("consent")
        if self.fail == "consent":
            raise ValueError("owner declined")
        if self.fail == "changed-after-consent":
            self.contents[0] ^= 1

    def cancel_write(self):
        self.calls.append("cancel")

    def write_sector(self, offset, data):
        index = (offset - SEQUENCE.TOP_OFFSET) // SEQUENCE.SECTOR_SIZE
        self.calls.append(f"write:{index}")
        assert 0 <= index < 16 and len(data) == SEQUENCE.SECTOR_SIZE
        if self.fail == "interrupted":
            self.contents[index * SEQUENCE.SECTOR_SIZE] = data[0]
            raise KeyboardInterrupt("power cut")
        at = index * SEQUENCE.SECTOR_SIZE
        self.contents[at:at + SEQUENCE.SECTOR_SIZE] = data
        if self.fail == "corrupt-readback":
            self.contents[at] ^= 1

    def read_sector(self, offset):
        index = (offset - SEQUENCE.TOP_OFFSET) // SEQUENCE.SECTOR_SIZE
        self.calls.append(f"read:{index}")
        at = index * SEQUENCE.SECTOR_SIZE
        return bytes(self.contents[at:at + SEQUENCE.SECTOR_SIZE])


class RestoreSequenceTests(unittest.TestCase):
    def setUp(self):
        self.backup = bytes([0xFF]) * SEQUENCE.TOP_SIZE
        self.digest = hashlib.sha256(self.backup).hexdigest()
        self.current = bytearray(self.backup)
        self.current[0] = 1
        self.current[-1] = 2

    def test_two_sector_restore_and_final_double_read(self):
        rom = FakeRom(self.current)
        result = SEQUENCE.restore_top(self.backup, self.digest, rom)
        self.assertEqual(result["sectors_restored"], 2)
        self.assertEqual(rom.contents, self.backup)
        self.assertEqual(rom.calls, ["rom", "top", "top", "consent",
                                     "top", "top", "read:0", "write:0", "read:0",
                                     "read:15", "write:15", "read:15",
                                     "top", "top"])

    def test_noop_does_not_request_consent_or_write(self):
        rom = FakeRom(self.backup)
        self.assertEqual(SEQUENCE.restore_top(self.backup, self.digest, rom)["sectors_restored"], 0)
        self.assertEqual(rom.calls, ["rom", "top", "top"])

    def test_prewrite_and_partial_write_failures_stop(self):
        for failure, stage, wrote in (("rom", "rom", False),
                                      ("changed-read", "current", False),
                                      ("consent", "consent", False),
                                      ("changed-after-consent", "post-consent", False),
                                      ("interrupted", "sector-0", True),
                                      ("corrupt-readback", "sector-0", True)):
            rom = FakeRom(self.current, fail=failure)
            with self.subTest(failure=failure), self.assertRaises(SEQUENCE.RestoreFailure) as caught:
                SEQUENCE.restore_top(self.backup, self.digest, rom)
            self.assertEqual((caught.exception.stage, caught.exception.writes_started), (stage, wrote))
            if not wrote:
                self.assertFalse(any(call.startswith("write:") for call in rom.calls))
            self.assertEqual(rom.calls[-1], "cancel")

    def test_sector_mutation_after_consent_recheck_stops_before_that_sector(self):
        class ChangingRom(FakeRom):
            def read_sector(self, offset):
                index = (offset - SEQUENCE.TOP_OFFSET) // SEQUENCE.SECTOR_SIZE
                if index == 15:
                    self.contents[-1] ^= 1
                return super().read_sector(offset)

        rom = ChangingRom(self.current)
        with self.assertRaises(SEQUENCE.RestoreFailure) as caught:
            SEQUENCE.restore_top(self.backup, self.digest, rom)
        self.assertEqual((caught.exception.stage, caught.exception.writes_started),
                         ("sector-15", True))
        self.assertNotIn("write:15", rom.calls)
        self.assertEqual(rom.calls[-1], "cancel")

    def test_bad_private_backup_fails_before_rom(self):
        rom = FakeRom(self.current)
        with self.assertRaises(SEQUENCE.RestoreFailure) as caught:
            SEQUENCE.restore_top(self.backup, "0" * 64, rom)
        self.assertEqual(caught.exception.stage, "backup")
        self.assertEqual(rom.calls, [])

    def test_interrupted_restore_recovers_private_multi_host_record_on_retry(self):
        # Synthetic keys exercise the real record format without using owner data.
        payload = bytearray([0] * HOST_INSPECT.HOST_LENGTH)
        struct.pack_into("<IHBB", payload, 0, HOST_INSPECT.HOST_MAGIC, 1, 2, 1)
        for index in range(2):
            offset = 8 + 28 * index
            payload[offset:offset + 6] = bytes([index + 1] * 6)
            payload[offset + 6:offset + 22] = bytes([index + 3] * 16)
            payload[offset + 22:offset + 28] = bytes([2, 2, index, index, 1, 0])
        record = HOST_INSPECT.HEADER.pack(
            HOST_INSPECT.MAGIC, HOST_INSPECT.HOST_ID, 0, 7,
            len(payload), zlib.crc32(payload)) + payload
        backup = bytearray(self.backup)
        sector = 3
        at = sector * SEQUENCE.SECTOR_SIZE
        backup[at:at + len(record)] = record
        backup = bytes(backup)
        digest = hashlib.sha256(backup).hexdigest()
        self.assertEqual(HOST_INSPECT.inspect_pool(backup)["host_count"], 2)
        self.assertTrue(HOST_INSPECT.inspect_pool(backup)["manual_selection"])

        rom = FakeRom(self.backup, fail="interrupted")
        with self.assertRaises(SEQUENCE.RestoreFailure) as caught:
            SEQUENCE.restore_top(backup, digest, rom)
        self.assertEqual((caught.exception.stage, caught.exception.writes_started),
                         (f"sector-{sector}", True))
        self.assertEqual(HOST_INSPECT.inspect_pool(rom.contents)["host_record"], "absent")
        rom.fail = None  # A new owner-authorized pass after an interrupted write.
        result = SEQUENCE.restore_top(backup, digest, rom)
        self.assertEqual(result, {"sectors_restored": 1, "verified_sha256": digest})
        self.assertEqual(bytes(rom.contents), backup)
        self.assertEqual(HOST_INSPECT.inspect_pool(rom.contents),
                         {"host_record": "valid", "sector": sector, "sequence": 7,
                          "host_count": 2, "manual_selection": True})
        self.assertEqual(rom.calls.count("consent"), 2)


if __name__ == "__main__":
    unittest.main()
