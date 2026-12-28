"""Exercise production immediate calibration command ownership."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class ImmediateCommandSessionTests(unittest.TestCase):
    def test_replaced_session_cannot_start_calibration(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(["sh", "tests/gcu-qualification/build-virtual.sh",
                            str(binary)], cwd=ROOT, check=True,
                           capture_output=True, text=True)
            result = subprocess.run([str(binary), str(flash)], input="c\n",
                                    cwd=ROOT, check=True, capture_output=True,
                                    text=True)
        self.assertEqual([line for line in result.stdout.splitlines() if line != "."], [
            "stale-calibration-unchanged 1",
            "fresh-calibration-accepted 1",
        ])


if __name__ == "__main__":
    unittest.main()
