"""Exercise production gamepad command ownership across a reconnect."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class GamepadCommandSessionTests(unittest.TestCase):
    def test_stale_command_cannot_change_hold_or_forget_host(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(["sh", "tests/gcu-qualification/build-virtual.sh",
                            str(binary)], cwd=ROOT, check=True,
                           capture_output=True, text=True)
            result = subprocess.run([str(binary), str(flash)], input="g\n",
                                    cwd=ROOT, check=True, capture_output=True,
                                    text=True)
        self.assertEqual([line for line in result.stdout.splitlines() if line != "."], [
            "stale-gamepad-unchanged 1",
            "fresh-gamepad-accepted 1",
        ])


if __name__ == "__main__":
    unittest.main()
