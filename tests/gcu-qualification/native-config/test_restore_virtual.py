"""Production WebUSB/settings/profile-store restore through virtual flash."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
BUILD = ROOT / "tests/gcu-qualification/build-virtual.sh"


def ask(binary, flash, commands):
    result = subprocess.run([str(binary), str(flash)], input="\n".join(commands) + "\n",
                            text=True, capture_output=True, check=True)
    groups = []
    current = []
    for line in result.stdout.splitlines():
        if line == ".":
            groups.append(current)
            current = []
        else:
            current.append(line)
    if len(groups) != len(commands):
        raise AssertionError((len(groups), len(commands), result.stdout))
    return groups


def read_block(replies, block):
    chunks = {}
    terminal = False
    for line in replies:
        packet = bytes.fromhex(line)
        if packet[:2] != bytes([1, block]):
            continue
        if packet[3] == 0xFF:
            terminal = packet[2] == 0
        else:
            assert packet[2] == len(packet) - 4
            chunks[packet[3]] = packet[4:]
    if not terminal:
        raise AssertionError("missing read terminator")
    return b"".join(chunks[index] for index in range(len(chunks)))


def write_packets(block, value):
    packets = []
    for part, offset in enumerate(range(0, len(value), 32)):
        chunk = value[offset:offset + 32]
        packets.append("R " + (bytes([2, block, len(chunk), part]) + chunk).hex())
    packets.append("R " + bytes([2, block, 0, 0xFF]).hex())
    return packets


class NativeRestoreVirtualTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build_dir = tempfile.TemporaryDirectory()
        cls.binary = Path(cls.build_dir.name) / "virtual-restore"
        subprocess.run(["sh", str(BUILD), str(cls.binary)], cwd=ROOT, check=True,
                       capture_output=True, text=True)

    @classmethod
    def tearDownClass(cls):
        cls.build_dir.cleanup()

    def test_save_ack_stays_with_original_usb_session(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            commands = ["R 0400ffff", "J", *("T" for _ in range(8)),
                        "R 0400ffff", *("T" for _ in range(8))]
            replies = ask(self.binary, flash, commands)
            self.assertFalse(any(line.startswith("0400ff")
                                 for group in replies[:10] for line in group))
            self.assertIn("0400ff01", [line for group in replies[10:] for line in group])

    def test_staged_read_save_ack_and_power_cycle(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = read_block(ask(self.binary, flash, ["R 0103"])[0], 3)
            self.assertEqual(len(before), 256)
            target = bytearray(before)
            target[132:134] = (1000).to_bytes(2, "little")  # RGB brightness
            if target == before:
                target[132:134] = (1001).to_bytes(2, "little")
            commands = write_packets(3, target) + ["R 0103", "R 0400ffff"] + ["T"] * 12
            replies = ask(self.binary, flash, commands)
            self.assertEqual(read_block(replies[-14], 3), target)  # Pre-save RAM readback
            self.assertTrue(any("0400ff01" in group for group in replies[-13:]))
            self.assertEqual(read_block(ask(self.binary, flash, ["R 0103"])[0], 3), target)

    def test_analog_deadzone_edit_preserves_calibration_and_persists(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = read_block(ask(self.binary, flash, ["R 0102"])[0], 2)
            self.assertEqual((len(before), before[0]), (1024, 0x13))
            target = bytearray(before)
            original = int.from_bytes(before[682:684], "little")
            desired = 102 if original != 102 else 123
            target[682:684] = desired.to_bytes(2, "little")
            writes = write_packets(2, target)
            replies = ask(self.binary, flash,
                          writes + ["R 0102", "R 0400ffff"] + ["T"] * 12)
            self.assertEqual(read_block(replies[len(writes)], 2), target)
            self.assertTrue(any("0400ff01" in group for group in replies[len(writes) + 1:]))
            after = read_block(ask(self.binary, flash, ["R 0102"])[0], 2)
            self.assertEqual(after, target)
            self.assertEqual(after[:682] + after[684:], before[:682] + before[684:])

    def test_analog_curve_edit_preserves_calibration_and_persists(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = read_block(ask(self.binary, flash, ["R 0102"])[0], 2)
            self.assertEqual((len(before), before[0]), (1024, 0x13))
            target = bytearray(before)
            target[696] = 101 if before[696] != 101 else 151
            writes = write_packets(2, target)
            replies = ask(self.binary, flash,
                          writes + ["R 0102", "R 0400ffff"] + ["T"] * 12)
            self.assertEqual(read_block(replies[len(writes)], 2), target)
            self.assertTrue(any("0400ff01" in group for group in replies[len(writes) + 1:]))
            after = read_block(ask(self.binary, flash, ["R 0102"])[0], 2)
            self.assertEqual(after, target)
            self.assertEqual(after[:696] + after[697:], before[:696] + before[697:])

    def test_interrupted_stage_does_not_commit(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = read_block(ask(self.binary, flash, ["R 0103"])[0], 3)
            target = bytearray(before)
            target[132:134] = (1000).to_bytes(2, "little")
            ask(self.binary, flash, write_packets(3, target)[:5])  # No terminal or SAVE_ALL.
            self.assertEqual(read_block(ask(self.binary, flash, ["R 0103"])[0], 3), before)

    def test_failed_flash_save_is_not_reported_as_success(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = read_block(ask(self.binary, flash, ["R 0103"])[0], 3)
            target = bytearray(before)
            target[132:134] = (1000).to_bytes(2, "little")
            if target == before:
                target[132:134] = (1001).to_bytes(2, "little")
            commands = write_packets(3, target) + ["R 0103", "F 0", "R 0400ffff"] + ["T"] * 16
            replies = ask(self.binary, flash, commands)
            self.assertEqual(read_block(replies[9], 3), target)
            self.assertNotIn("0400ff01", [line for group in replies for line in group])
            self.assertIn("0400ff00", [line for group in replies for line in group])
            self.assertEqual(read_block(ask(self.binary, flash, ["R 0103"])[0], 3), before)

    def test_all_nine_manufacturer_blocks_roundtrip_and_persist(self):
        # Run the real WebUSB/settings/profile handlers, including the 2 KiB
        # input block, through virtual flash without changing calibrated data.
        sizes = [64, 256, 1024, 256, 64, 32, 8, 64, 2048]
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            reads = [f"R 01{block:02x}" for block in range(len(sizes))]
            before = [read_block(group, block) for block, group in
                      enumerate(ask(self.binary, flash, reads))]
            self.assertEqual([len(value) for value in before], sizes)
            writes = [packet for block, value in enumerate(before)
                      for packet in write_packets(block, value)]
            replies = ask(self.binary, flash, writes + reads + ["R 0400ffff"] + ["T"] * 16)
            staged = replies[len(writes):len(writes) + len(reads)]
            self.assertEqual([read_block(group, block) for block, group in
                              enumerate(staged)], before)
            self.assertIn("0400ff01", [line for group in replies for line in group])
            after = [read_block(group, block) for block, group in
                     enumerate(ask(self.binary, flash, reads))]
            self.assertEqual(after, before)


if __name__ == "__main__":
    unittest.main()
