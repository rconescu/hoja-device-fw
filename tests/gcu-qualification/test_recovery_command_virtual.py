"""Exercise production closed-case RP2040 command admission in virtual USB."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class RecoveryCommandVirtualTests(unittest.TestCase):
    def test_current_wired_session_reaches_both_recovery_routes(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(("sh", "tests/gcu-qualification/build-virtual.sh",
                            str(binary)), cwd=ROOT, check=True,
                           capture_output=True, text=True)
            result = subprocess.run((str(binary), str(flash)), input="v\n",
                                    cwd=ROOT, check=True, capture_output=True,
                                    text=True)
        self.assertEqual([line for line in result.stdout.splitlines() if line != "."], [
            "stale-rp-recovery-rejected 1",
            "unplugged-rp-recovery-rejected 1",
            "wired-rp-recovery-requested 1",
        ])


if __name__ == "__main__":
    unittest.main()
