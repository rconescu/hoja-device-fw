"""Production profile task handoff with simulated flash and connection events."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
BUILD = ROOT / "tests/gcu-qualification/build-virtual.sh"


class ProfileHandoffTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build_dir = tempfile.TemporaryDirectory()
        cls.binary = Path(cls.build_dir.name) / "virtual-host-profile"
        env = dict(os.environ, GCU_VIRTUAL_HOST_PROFILE="1")
        subprocess.run(["sh", str(BUILD), str(cls.binary)], cwd=ROOT,
                       env=env, check=True, capture_output=True, text=True)

    @classmethod
    def tearDownClass(cls):
        cls.build_dir.cleanup()

    def run_sequence(self, lines):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            return self.run_with_flash(flash, lines)

    def run_with_flash(self, flash, lines):
        result = subprocess.run([str(self.binary), str(flash)],
                                input="\n".join(lines) + "\n", text=True,
                                capture_output=True, check=True)
        return result.stdout

    def test_apply_once(self):
        output = self.run_sequence(["V", "Q 2", "T", "T", "T", "V", "W"])
        self.assertIn("active-profile 0", output)
        self.assertIn("active-profile 2", output)
        self.assertIn("writes ", output)

    def test_first_report_waits_for_exact_host_profile(self):
        output = self.run_sequence(["Y", "Q 2", "Y", "T", "Y", "T", "Y", "V"])
        states = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("handoff-state ")]
        self.assertEqual(states[0], 0)
        self.assertEqual(states[1], 1)
        self.assertEqual(states[-1], 0)
        self.assertIn("active-profile 2", output)

    def test_already_active_profile_releases_on_task_tick(self):
        output = self.run_sequence(["Q 0", "Y", "T", "Y"])
        states = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("handoff-state ")]
        self.assertEqual(states, [1, 0])

    def test_concurrent_queue_and_readiness(self):
        self.assertIn("profile-stress ", self.run_sequence(["Z"]))

    def test_superseded_host_does_not_release_early_report(self):
        output = self.run_sequence(["Q 2", "Y", "X", "Q 3", "Y", "T", "T", "Y", "V"])
        states = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("handoff-state ")]
        self.assertEqual(states[:2], [1, 1])
        self.assertEqual(states[-1], 0)
        self.assertIn("active-profile 3", output)

    def test_disconnect_cancellation_releases_report_gate(self):
        output = self.run_sequence(["Q 2", "Y", "X", "Y", "T", "Y"])
        states = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("handoff-state ")]
        self.assertEqual(states, [1, 0, 0])

    def test_disconnect_keeps_live_profile_until_next_selection(self):
        output = self.run_sequence(["W", "Q 2", "T", "T", "V", "X", "Y", "V",
                                    "D", "Y", "T", "T", "V", "W"])
        active = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("active-profile ")]
        states = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("handoff-state ")]
        writes = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("writes ")]
        self.assertEqual(active, [2, 2, 0])
        self.assertEqual(states, [0, 1])
        self.assertEqual(writes, [writes[0], writes[0]])

    def test_failed_handoff_allows_prior_profile_and_later_retry(self):
        output = self.run_sequence(["V", "M", "F 0", "Q 2", "Y",
                                    "T", "T", "T", "Y", "V",
                                    "F -1", "Q 3", "Y", "T", "T", "T", "Y", "V"])
        states = [int(line.split()[1]) for line in output.splitlines()
                  if line.startswith("handoff-state ")]
        self.assertEqual(states[0:2], [1, 2])
        self.assertEqual(states[2], 1)
        self.assertEqual(states[-1], 0)
        self.assertIn("active-profile 3", output)

    def test_clean_host_handoff_avoids_flash_wear(self):
        output = self.run_sequence(["W", "Q 2", "T", "T", "W", "V", "Q 3", "T", "T", "W", "V"])
        counts = [int(line.split()[1]) for line in output.splitlines() if line.startswith("writes ")]
        self.assertEqual(len(counts), 3)
        self.assertEqual(counts, [counts[0]] * 3)
        self.assertIn("active-profile 2", output)
        self.assertIn("active-profile 3", output)

    def test_unsaved_profile_edits_are_written_before_handoff(self):
        output = self.run_sequence(["W", "M", "Q 2", "T", "T", "W", "V"])
        counts = [int(line.split()[1]) for line in output.splitlines() if line.startswith("writes ")]
        self.assertEqual(counts[1], counts[0] + 1)
        self.assertIn("active-profile 2", output)

    def test_unknown_host_returns_to_manual_profile_without_flash(self):
        output = self.run_sequence(["W", "Q 2", "T", "V", "D", "T", "V", "W"])
        counts = [int(line.split()[1]) for line in output.splitlines() if line.startswith("writes ")]
        self.assertIn("active-profile 2", output)
        self.assertEqual(counts, [counts[0], counts[0]])
        self.assertIn("active-profile 0", output)

    def test_cancel_before_apply_and_replace_host(self):
        output = self.run_sequence(["Q 2", "X", "T", "V", "Q 2", "T", "X",
                                    "Q 3", "T", "T", "T", "V"])
        self.assertIn("active-profile 0", output)
        self.assertTrue(output.rstrip().endswith("active-profile 3\n."))

    def test_invalid_profile_is_ignored(self):
        output = self.run_sequence(["Q 4", "T", "V"])
        self.assertIn("active-profile 0", output)

    def test_automatic_profile_selection_is_volatile(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            self.run_with_flash(flash, ["Q 2"])
            self.assertIn("active-profile 0", self.run_with_flash(flash, ["V"]))
            self.assertIn("active-profile 2", self.run_with_flash(flash, ["Q 2", "T", "V"]))
            self.assertIn("active-profile 0", self.run_with_flash(flash, ["V"]))

    def test_failed_flash_does_not_apply_other_profile(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            self.run_with_flash(flash, ["V"])
            output = self.run_with_flash(flash, ["M", "F 0", "Q 2", "T", "T", "T", "V"])
            self.assertIn("active-profile 0", output)
            self.assertIn("active-profile 0", self.run_with_flash(flash, ["V"]))


if __name__ == "__main__":
    unittest.main()
