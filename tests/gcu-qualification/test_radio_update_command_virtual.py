"""Exercise the production USB-to-ESP32-update command admission path."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class RadioUpdateCommandVirtualTests(unittest.TestCase):
    def test_only_current_wired_request_sets_the_radio_update_reboot_flag(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(["sh", "tests/gcu-qualification/build-virtual.sh",
                            str(binary)], cwd=ROOT, check=True,
                           capture_output=True, text=True)
            result = subprocess.run([str(binary), str(flash)], input="u\n",
                                    cwd=ROOT, check=True, capture_output=True,
                                    text=True)
        self.assertEqual([line for line in result.stdout.splitlines() if line != "."], [
            "stale-radio-update-rejected 1",
            "dongle-radio-update-rejected 1",
            "wired-radio-update-requested 1",
        ])


if __name__ == "__main__":
    unittest.main()
