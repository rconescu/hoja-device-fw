"""Production WebUSB/settings/flash handlers for optional face sequences."""

from pathlib import Path
import os
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
BUILD = ROOT / "tests/gcu-qualification/build-virtual.sh"


def exchange(board, flash, commands):
    completed = subprocess.run((str(board), str(flash)), input="\n".join(commands) + "\n",
                               text=True, capture_output=True, check=True)
    groups, lines = [], []
    for line in completed.stdout.splitlines():
        if line == ".":
            groups.append(lines)
            lines = []
        else:
            lines.append(line)
    if len(groups) != len(commands):
        raise AssertionError(f"Virtual controller answered {len(groups)} of {len(commands)} commands")
    return groups


class VirtualFaceSequenceTests(unittest.TestCase):
    def test_queued_persistence_future_version_and_torn_write(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary)
            board, flash = path / "board", path / "flash.bin"
            env = os.environ.copy()
            env["GCU_VIRTUAL_FACE_SEQUENCE"] = "1"
            subprocess.run(("sh", str(BUILD), str(board)), cwd=ROOT, env=env,
                           check=True, capture_output=True)
            sequence = bytes((9, 1, 0, 0, 2, 0, 100, 0)) + bytes(28)
            set_one = "b5010101" + sequence.hex()
            groups = exchange(board, flash, ["R b5010001", "R " + set_one,
                                             "T", "R b5010001"])
            self.assertEqual(groups[0], ["b501000001" + "00" * 36])
            self.assertEqual(groups[1], [])
            self.assertEqual(groups[2], ["b501010001"])
            self.assertEqual(groups[3], ["b501000001" + sequence.hex()])
            groups = exchange(board, flash, ["R b5010001", "F 30",
                                             "R b5010101" + (bytes((9, 1, 0, 0, 4, 0, 120, 0)) + bytes(28)).hex(),
                                             "T", "R b5010001"])
            self.assertEqual(groups[0], ["b501000001" + sequence.hex()])
            self.assertEqual(groups[3], ["b501010301"])
            self.assertEqual(groups[4], ["b501000001" + sequence.hex()])
            groups = exchange(board, flash, ["R b5010001"])
            self.assertEqual(groups[0], ["b501000001" + sequence.hex()])


if __name__ == "__main__":
    unittest.main()
