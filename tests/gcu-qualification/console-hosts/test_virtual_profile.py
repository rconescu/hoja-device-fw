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

    def test_cancel_before_apply_and_replace_host(self):
        output = self.run_sequence(["Q 2", "X", "T", "V", "Q 2", "T", "X",
                                    "Q 3", "T", "T", "T", "V"])
        self.assertIn("active-profile 0", output)
        self.assertTrue(output.rstrip().endswith("active-profile 3\n."))

    def test_invalid_profile_is_ignored(self):
        output = self.run_sequence(["Q 4", "T", "V"])
        self.assertIn("active-profile 0", output)

    def test_power_cut_during_switch_recovers_previous_profile(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            self.run_with_flash(flash, ["Q 2", "T"])
            self.assertIn("active-profile 0", self.run_with_flash(flash, ["V"]))
            self.run_with_flash(flash, ["Q 2", "T", "T", "T"])
            self.assertIn("active-profile 2", self.run_with_flash(flash, ["V"]))

    def test_failed_flash_does_not_apply_other_profile(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            self.run_with_flash(flash, ["V"])
            output = self.run_with_flash(flash, ["F 0", "Q 2", "T", "T", "T", "V"])
            self.assertIn("active-profile 0", output)
            self.assertIn("active-profile 0", self.run_with_flash(flash, ["V"]))


if __name__ == "__main__":
    unittest.main()
