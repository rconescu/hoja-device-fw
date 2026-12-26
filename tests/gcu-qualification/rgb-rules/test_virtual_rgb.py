"""Exercise RGB rules through production WebUSB, settings task and flash store."""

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
        raise AssertionError("Virtual controller did not finish the command stream")
    return groups


def rule(priority):
    return bytes((1, 0, 0, 0, 0, 0, 0, 0,
                  0x30, 0x20, 0x10, 0, 0xff, priority, 1, 0))


def put(priority):
    return "R " + (bytes((0xB4, 1, 2, 0)) + rule(priority)).hex()


class VirtualRGBTests(unittest.TestCase):
    def test_threshold_survives_restart_failed_write_and_rule_clear(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary)
            board, flash = path / "board", path / "flash.bin"
            env = os.environ.copy()
            env.update(GCU_VIRTUAL_RGB="1")
            subprocess.run(("sh", str(BUILD), str(board)), cwd=ROOT, env=env,
                           check=True, capture_output=True)
            groups = exchange(board, flash, ["R b40105", "T", "R b4010623", "T",
                                             "R b40105", "T"])
            self.assertEqual(groups[1], ["b401050014"])
            self.assertEqual(groups[3], ["b401060023"])
            self.assertEqual(groups[5], ["b401050023"])
            groups = exchange(board, flash, ["R b40105", "T", "F 30",
                                             "R b4010628", "T", "R b40105", "T"])
            self.assertEqual(groups[1], ["b401050023"])
            self.assertEqual(groups[4], ["b401060328"])
            self.assertEqual(groups[6], ["b401050023"])
            groups = exchange(board, flash, ["R b40104", "T", "R b40105", "T"])
            self.assertEqual(groups[1], ["b4010400ff"])
            self.assertEqual(groups[3], ["b401050023"])

    def test_protocol_persistence_and_torn_write(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary)
            board, flash = path / "board", path / "flash.bin"
            env = os.environ.copy()
            env.update(GCU_VIRTUAL_TURBO="1", GCU_VIRTUAL_RGB="1")
            subprocess.run(("sh", str(BUILD), str(board)), cwd=ROOT, env=env,
                           check=True, capture_output=True)
            groups = exchange(board, flash, ["R b40100", "T", put(5), "T",
                                             "R b4010100", "T"])
            self.assertEqual(groups[0], [])
            self.assertEqual(groups[1], ["b401000000"])
            self.assertEqual(groups[2], [])
            self.assertEqual(groups[3], ["b401020000"])
            self.assertEqual(bytes.fromhex(groups[5][0]), bytes((0xB4, 1, 1, 0, 0)) + rule(5))
            groups = exchange(board, flash, ["R b40100", "T", "F 30", put(6), "T",
                                             "R b4010100", "T"])
            self.assertEqual(groups[1], ["b401000001"])
            self.assertEqual(groups[4], ["b401020300"])
            self.assertEqual(bytes.fromhex(groups[6][0]), bytes((0xB4, 1, 1, 0, 0)) + rule(5))
            groups = exchange(board, flash, ["R b4010100", "T"])
            self.assertEqual(bytes.fromhex(groups[1][0]), bytes((0xB4, 1, 1, 0, 0)) + rule(5))


if __name__ == "__main__":
    unittest.main()
