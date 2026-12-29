"""Offline safety checks for a future owner-authorized stale-sector trial."""

import importlib.util
import hashlib
from pathlib import Path
import sys
import unittest
import zlib


SCRIPTS = Path(__file__).resolve().parents[3] / "scripts"


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / filename)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


TRIAL = load("gcu_private_sector_trial", "gcu-private-sector-trial.py")
RECORDS = load("gcu_host_record_inspect_trial", "gcu-host-record-inspect.py")


def synthetic_top(ids):
    assert len(ids) == TRIAL.POOL_SECTORS
    top = bytearray(b"\xff" * TRIAL.TOP_SIZE)
    for sector, record_id in enumerate(ids):
        payload = bytes((record_id, sector))
        start = sector * TRIAL.SECTOR_SIZE
        top[start:start + TRIAL.HEADER.size] = TRIAL.HEADER.pack(
            TRIAL.MAGIC, record_id, 0, sector + 1, len(payload), zlib.crc32(payload))
        top[start + TRIAL.HEADER.size:start + TRIAL.HEADER.size + len(payload)] = payload
    return bytes(top)


class FakeRom:
    def __init__(self, top, fail=None):
        self.top = bytearray(top)
        self.fail = fail
        self.calls = []
        self.writes = 0

    def verify_rom(self):
        self.calls.append("rom")

    def read_top(self):
        self.calls.append("top")
        return bytes(self.top)

    def confirm_stale_trial_pair(self, sector, trial, original):
        self.calls.append("consent")
        if self.fail == "consent":
            raise ValueError("owner declined")
        self.sector = sector
        self.allowed = (trial, original)
        if self.fail == "drift-after-consent":
            self.top[-1] ^= 1

    def write_sector(self, offset, data):
        self.writes += 1
        self.calls.append("write")
        assert offset == 0xF0000 + self.sector * TRIAL.SECTOR_SIZE
        assert data == self.allowed[self.writes - 1]
        start = self.sector * TRIAL.SECTOR_SIZE
        if self.fail == f"write-{self.writes}":
            self.top[start:start + TRIAL.SECTOR_SIZE] = bytes([0xFF]) * TRIAL.SECTOR_SIZE
            raise KeyboardInterrupt("interrupted sector erase")
        self.top[start:start + TRIAL.SECTOR_SIZE] = data

    def read_sector(self, offset):
        self.calls.append("sector")
        start = self.sector * TRIAL.SECTOR_SIZE
        return bytes(self.top[start:start + TRIAL.SECTOR_SIZE])

    def cancel_write(self):
        self.calls.append("cancel")


class PrivateSectorTrialTests(unittest.TestCase):
    def setUp(self):
        self.top = synthetic_top([0] * 4 + [1] * 4 + [2, 3, 4, 6])

    def test_plan_changes_only_unused_tail_of_oldest_stale_record(self):
        plan = TRIAL.preflight_stale_trial(
            self.top, hashlib.sha256(self.top).hexdigest(), self.top, self.top)
        self.assertEqual((plan.sector, plan.tail_offset, plan.surviving_older_copies),
                         (0, TRIAL.SECTOR_SIZE - 1, 2))
        start = plan.sector * TRIAL.SECTOR_SIZE
        modified = self.top[:start] + plan.trial_sector + self.top[start + TRIAL.SECTOR_SIZE:]
        self.assertEqual(sum(a != b for a, b in zip(self.top, modified)), 1)
        self.assertEqual(modified[start + TRIAL.SECTOR_SIZE - 1], 0xFE)
        self.assertEqual(RECORDS.newest_record_payloads(self.top),
                         RECORDS.newest_record_payloads(modified))
        self.assertEqual(modified[TRIAL.POOL_SECTORS * TRIAL.SECTOR_SIZE:],
                         self.top[TRIAL.POOL_SECTORS * TRIAL.SECTOR_SIZE:])

    def test_interrupted_write_loses_only_one_historical_fallback(self):
        plan = TRIAL.plan_stale_sector_trial(self.top)
        start = plan.sector * TRIAL.SECTOR_SIZE
        interrupted = (self.top[:start] + bytes([0xFF]) * TRIAL.SECTOR_SIZE +
                       self.top[start + TRIAL.SECTOR_SIZE:])
        self.assertEqual(RECORDS.newest_record_payloads(self.top),
                         RECORDS.newest_record_payloads(interrupted))
        surviving = sum(RECORDS.HEADER.unpack_from(
            interrupted, sector * TRIAL.SECTOR_SIZE)[1] == 0 and
            interrupted[sector * TRIAL.SECTOR_SIZE:sector * TRIAL.SECTOR_SIZE + 4] ==
            TRIAL.MAGIC.to_bytes(4, "little") for sector in range(TRIAL.POOL_SECTORS))
        self.assertEqual(surviving, 3)

    def test_rejects_bad_size_crc_and_duplicate_sequence(self):
        with self.assertRaisesRegex(ValueError, "64 KiB"):
            TRIAL.plan_stale_sector_trial(self.top[:-1])
        bad = bytearray(self.top)
        bad[TRIAL.HEADER.size] ^= 1
        with self.assertRaisesRegex(ValueError, "CRC-invalid"):
            TRIAL.plan_stale_sector_trial(bytes(bad))
        duplicate = bytearray(self.top)
        duplicate[TRIAL.SECTOR_SIZE + 8:TRIAL.SECTOR_SIZE + 12] = (1).to_bytes(4, "little")
        with self.assertRaisesRegex(ValueError, "not unique"):
            TRIAL.plan_stale_sector_trial(bytes(duplicate))

    def test_preflight_rejects_bad_backup_or_drifting_live_flash(self):
        digest = hashlib.sha256(self.top).hexdigest()
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            TRIAL.preflight_stale_trial(self.top, "0" * 64, self.top, self.top)
        changed = bytes([self.top[0] ^ 1]) + self.top[1:]
        with self.assertRaisesRegex(ValueError, "disagree"):
            TRIAL.preflight_stale_trial(self.top, digest, self.top, changed)
        with self.assertRaisesRegex(ValueError, "differs"):
            TRIAL.preflight_stale_trial(self.top, digest, changed, changed)

    def test_rejects_no_redundancy_or_no_unused_tail(self):
        with self.assertRaisesRegex(ValueError, "No stale sector"):
            TRIAL.plan_stale_sector_trial(synthetic_top([0, 0, 0] + list(range(1, 10))))
        bad_tail = bytearray(self.top)
        for sector in (0, 1, 2, 4, 5, 6):
            bad_tail[(sector + 1) * TRIAL.SECTOR_SIZE - 1] = 0
        with self.assertRaisesRegex(ValueError, "No stale sector"):
            TRIAL.plan_stale_sector_trial(bytes(bad_tail))

    def test_bounded_trial_restores_exact_private_top(self):
        rom = FakeRom(self.top)
        result = TRIAL.exercise_stale_sector_trial(
            self.top, hashlib.sha256(self.top).hexdigest(), rom)
        self.assertEqual(result["sector_restored"], 0)
        self.assertEqual(rom.top, self.top)
        self.assertEqual(rom.writes, 2)
        self.assertEqual(rom.calls, ["rom", "top", "top", "consent", "top", "top",
                                     "write", "sector", "top", "top",
                                     "write", "sector", "top", "top"])

    def test_declined_or_interrupted_trial_stops_without_retry(self):
        digest = hashlib.sha256(self.top).hexdigest()
        for failure, stage, count in (("consent", "consent", 0),
                                      ("write-1", "trial-write", 1),
                                      ("write-2", "restore-write", 2)):
            rom = FakeRom(self.top, fail=failure)
            with self.subTest(failure=failure), self.assertRaises(TRIAL.SectorTrialFailure) as caught:
                TRIAL.exercise_stale_sector_trial(self.top, digest, rom)
            self.assertEqual((caught.exception.stage, caught.exception.writes_started),
                             (stage, count > 0))
            self.assertEqual(rom.writes, count)
            if count:
                self.assertEqual(RECORDS.newest_record_payloads(self.top),
                                 RECORDS.newest_record_payloads(rom.top))

    def test_post_identity_flash_drift_aborts_before_first_write(self):
        rom = FakeRom(self.top, fail="drift-after-consent")
        with self.assertRaises(TRIAL.SectorTrialFailure) as caught:
            TRIAL.exercise_stale_sector_trial(self.top, hashlib.sha256(self.top).hexdigest(), rom)
        self.assertEqual((caught.exception.stage, caught.exception.writes_started),
                         ("last-prewrite-read", False))
        self.assertEqual(rom.writes, 0)
        self.assertIn("cancel", rom.calls)


if __name__ == "__main__":
    unittest.main()
