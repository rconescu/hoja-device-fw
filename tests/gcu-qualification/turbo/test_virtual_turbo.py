"""Production WebUSB and flash handlers with the optional turbo command enabled."""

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
    groups = []
    lines = []
    for line in completed.stdout.splitlines():
        if line == ".":
            groups.append(lines)
            lines = []
        else:
            lines.append(line)
    if len(groups) != len(commands):
        raise AssertionError("Virtual controller did not answer every command")
    return groups


class VirtualTurboTests(unittest.TestCase):
    def test_toggle_capability_and_record_survive_virtual_restart(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary)
            board, flash = path / "board", path / "flash.bin"
            env = os.environ.copy()
            env["GCU_VIRTUAL_TURBO"] = "1"
            subprocess.run(("sh", str(BUILD), str(board)), cwd=ROOT, env=env,
                           check=True, capture_output=True)
            groups = exchange(board, flash, ["R b30102", "R b301010111326400",
                                             "T", "R b30100"])
            self.assertEqual(groups[0], ["b301020010"])
            self.assertEqual(groups[2], ["b301010001"])
            self.assertEqual(bytes.fromhex(groups[3][0])[8:12], bytes((0x11, 50, 100, 0)))
            groups = exchange(board, flash, ["R b30100"])
            self.assertEqual(bytes.fromhex(groups[0][0])[8:12], bytes((0x11, 50, 100, 0)))

    def test_queued_persistence_and_torn_write(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary)
            board, flash = path / "board", path / "flash.bin"
            env = os.environ.copy()
            env["GCU_VIRTUAL_TURBO"] = "1"
            subprocess.run(("sh", str(BUILD), str(board)), cwd=ROOT, env=env,
                           check=True, capture_output=True)
            groups = exchange(board, flash, ["R b30100", "R b301010101326400",
                                             "T", "R b30100"])
            self.assertEqual(groups[0], ["b3010000" + "00" * 16])
            self.assertEqual(groups[1], [])  # Transport callback queued; no flash write.
            self.assertEqual(groups[2], ["b301010001"])
            self.assertEqual(bytes.fromhex(groups[3][0])[8:12], bytes((1, 50, 100, 0)))
            groups = exchange(board, flash, ["R b30100", "F 30",
                                             "R b301010101322800", "T", "R b30100"])
            self.assertEqual(bytes.fromhex(groups[0][0])[8:12], bytes((1, 50, 100, 0)))
            self.assertEqual(groups[3], ["b301010301"])
            self.assertEqual(bytes.fromhex(groups[4][0])[8:12], bytes((1, 50, 100, 0)))
            groups = exchange(board, flash, ["R b30100"])
            self.assertEqual(bytes.fromhex(groups[0][0])[8:12], bytes((1, 50, 100, 0)))


if __name__ == "__main__":
    unittest.main()
