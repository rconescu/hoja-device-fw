"""Exercise production manufacturer block writes across a simulated reconnect."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class BlockWriteSessionTests(unittest.TestCase):
    def test_stale_write_is_rejected_and_fresh_write_succeeds(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(["sh", "tests/gcu-qualification/build-virtual.sh",
                            str(binary)], cwd=ROOT, check=True,
                           capture_output=True, text=True)
            result = subprocess.run([str(binary), str(flash)], input="q\n",
                                    cwd=ROOT, check=True, capture_output=True,
                                    text=True)
        self.assertEqual([line for line in result.stdout.splitlines() if line != "."], [
            "stale-block-unchanged 1",
            "stale-dispatch-rejected 1",
            "fresh-block-written 1",
        ])


if __name__ == "__main__":
    unittest.main()
