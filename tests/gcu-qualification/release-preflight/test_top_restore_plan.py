"""No-write recovery planning over synthetic private top-flash images."""

import hashlib
import importlib.util
from pathlib import Path
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-top-restore-plan.py"
SPEC = importlib.util.spec_from_file_location("gcu_top_restore_plan", SOURCE)
PLAN = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PLAN)


class TopRestorePlanTests(unittest.TestCase):
    def test_whole_sector_plan_exposes_only_digests(self):
        backup = bytes([0xFF]) * PLAN.TOP_SIZE
        current = bytearray(backup)
        current[0] = 1
        current[-1] = 2
        digest = hashlib.sha256(backup).hexdigest()
        plan = PLAN.plan_restore(backup, current, digest)
        self.assertEqual([item["index"] for item in plan["sectors_to_restore"]], [0, 15])
        self.assertEqual([item["flash_offset"] for item in plan["sectors_to_restore"]],
                         [0xF0000, 0xFF000])
        self.assertFalse(plan["writes_enabled"])
        self.assertNotIn("payload", str(plan))
        self.assertNotIn("key", str(plan))
        self.assertEqual(PLAN.plan_restore(backup, backup, digest)["sectors_to_restore"], [])

    def test_wrong_backup_hash_and_size_fail_closed(self):
        backup = bytes(PLAN.TOP_SIZE)
        digest = hashlib.sha256(backup).hexdigest()
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            PLAN.plan_restore(backup, backup, "0" * 64)
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            PLAN.plan_restore(backup, backup, digest.upper())
        with self.assertRaisesRegex(ValueError, "64 KiB"):
            PLAN.plan_restore(backup, backup[:-1], digest)


if __name__ == "__main__":
    unittest.main()
