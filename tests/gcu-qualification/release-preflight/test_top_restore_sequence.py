"""Fault injection for the application-independent private restore sequence."""

import hashlib
import importlib.util
from pathlib import Path
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-top-restore-sequence.py"
SPEC = importlib.util.spec_from_file_location("gcu_top_restore_sequence", SOURCE)
SEQUENCE = importlib.util.module_from_spec(SPEC)
import sys
sys.modules[SPEC.name] = SEQUENCE
SPEC.loader.exec_module(SEQUENCE)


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
                                     "write:0", "read:0", "write:15", "read:15",
                                     "top", "top"])

    def test_noop_does_not_request_consent_or_write(self):
        rom = FakeRom(self.backup)
        self.assertEqual(SEQUENCE.restore_top(self.backup, self.digest, rom)["sectors_restored"], 0)
        self.assertEqual(rom.calls, ["rom", "top", "top"])

    def test_prewrite_and_partial_write_failures_stop(self):
        for failure, stage, wrote in (("rom", "rom", False),
                                      ("changed-read", "current", False),
                                      ("consent", "consent", False),
                                      ("interrupted", "sector-0", True),
                                      ("corrupt-readback", "sector-0", True)):
            rom = FakeRom(self.current, fail=failure)
            with self.subTest(failure=failure), self.assertRaises(SEQUENCE.RestoreFailure) as caught:
                SEQUENCE.restore_top(self.backup, self.digest, rom)
            self.assertEqual((caught.exception.stage, caught.exception.writes_started), (stage, wrote))
            if not wrote:
                self.assertFalse(any(call.startswith("write:") for call in rom.calls))

    def test_bad_private_backup_fails_before_rom(self):
        rom = FakeRom(self.current)
        with self.assertRaises(SEQUENCE.RestoreFailure) as caught:
            SEQUENCE.restore_top(self.backup, "0" * 64, rom)
        self.assertEqual(caught.exception.stage, "backup")
        self.assertEqual(rom.calls, [])


if __name__ == "__main__":
    unittest.main()
