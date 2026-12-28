"""Run production profile task/WebUSB code across a simulated USB reconnect."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "tests/gcu-qualification/build-virtual.sh"


class ProfileReplySessionTests(unittest.TestCase):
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
                                    capture_output=True, check=True, cwd=ROOT,
                                    env=os.environ.copy())
        return [line for line in result.stdout.splitlines() if line != "."]

    def test_delayed_ack_stays_with_original_session(self):
        rename = "R 0702010078"  # Profile 1 -> x; task saves before replying.
        tick = ("T",) * 25
        connected = self.run_commands(rename, *tick, "R 070001")
        self.assertEqual(len(connected), 2)
        self.assertTrue(connected[0].startswith("07020104000178"))
        self.assertTrue(connected[1].startswith("07000104000178"))

        reconnected = self.run_commands(rename, "J", *tick, "R 070001")
        self.assertEqual(len(reconnected), 1)
        self.assertEqual(reconnected[0], connected[1])

        fresh = self.run_commands(rename, "J", *tick, "R 0702010079", *tick,
                                  "R 070001")
        self.assertEqual(len(fresh), 2)
        self.assertTrue(fresh[0].startswith("07020104000179"))
        self.assertTrue(fresh[1].startswith("07000104000179"))

    def test_save_admission_rejects_stale_session(self):
        replies = self.run_commands("A", "B", "K")
        self.assertIn("stale-save-writes 0", replies)
        fresh = next(value for value in replies if value.startswith("fresh-save-writes "))
        self.assertGreater(int(fresh.split()[1]), 0)
        self.assertTrue(any(value.startswith("0400ff01") for value in replies))
        recaptured = next(value for value in replies
                          if value.startswith("recaptured-save-writes "))
        self.assertGreater(int(recaptured.split()[1]), 0)


if __name__ == "__main__":
    unittest.main()
