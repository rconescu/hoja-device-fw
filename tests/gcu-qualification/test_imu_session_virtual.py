"""Execute production IMU calibration across simulated USB reconnects."""

from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "tests/gcu-qualification/build-virtual.sh"


class IMUSessionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = tempfile.TemporaryDirectory()
        cls.binary = Path(cls.directory.name) / "controller"
        subprocess.run(["sh", str(BUILD), str(cls.binary)], cwd=ROOT,
                       check=True, capture_output=True, text=True)

    @classmethod
    def tearDownClass(cls):
        cls.directory.cleanup()

    def run_commands(self, *commands):
        with tempfile.TemporaryDirectory() as temporary:
            result = subprocess.run([str(self.binary), temporary + "/flash"],
                                    input="\n".join(commands) + "\n", text=True,
                                    capture_output=True, check=True, cwd=ROOT)
        return [line for line in result.stdout.splitlines() if line != "."]

    def test_success_reply_is_session_bound(self):
        connected = self.run_commands("R 040501", "I", "R 0105")
        self.assertEqual(connected[0], "04050101")
        self.assertEqual(len(connected), 3)  # Confirmation, block, end marker.
        reconnected = self.run_commands("R 040501", "J", "I", "R 0105")
        self.assertEqual(reconnected, connected[1:])
        self.assertIn("0cf904", reconnected[0])  # Modeled first IMU bias.
        fresh = self.run_commands("R 040501", "J", "I", "R 040501", "I")
        self.assertEqual(fresh, ["04050101"])

    def test_failure_reply_is_session_bound(self):
        connected = self.run_commands("E 1", "R 040501", "I")
        self.assertEqual(connected, ["04050100"])
        reconnected = self.run_commands("E 1", "R 040501", "J", "I")
        self.assertEqual(reconnected, [])

    def test_stale_admission_does_not_begin_calibration(self):
        self.assertEqual(self.run_commands("N"), ["stale-imu-unchanged 1"])


if __name__ == "__main__":
    unittest.main()
