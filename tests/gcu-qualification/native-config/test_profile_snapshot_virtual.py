"""Read the production profile records without switching the live profile."""

from pathlib import Path
import hashlib
import os
import subprocess
import tempfile
import unittest
import zlib


ROOT = Path(__file__).resolve().parents[3]
BUILD = ROOT / "tests/gcu-qualification/build-virtual.sh"


def ask(binary, flash, commands):
    result = subprocess.run([str(binary), str(flash)], input="\n".join(commands) + "\n",
                            text=True, capture_output=True, check=True)
    groups, current = [], []
    for line in result.stdout.splitlines():
        if line == ".":
            groups.append(current)
            current = []
        else:
            current.append(line)
    if len(groups) != len(commands):
        raise AssertionError((len(groups), len(commands), result.stdout))
    return groups


def command(profile, part):
    return f"R b601{profile:02x}{part:02x}"


def snapshot(binary, flash, profile):
    header_group = ask(binary, flash, [command(profile, 0xFF)])[0]
    if len(header_group) != 1:
        raise AssertionError(header_group)
    header = bytes.fromhex(header_group[0])
    if header[:5] != bytes([0xB6, 1, profile, 0xFF, 0]) or len(header) != 11:
        raise AssertionError(header)
    length = int.from_bytes(header[5:7], "little")
    checksum = int.from_bytes(header[7:11], "little")
    if not 24 < length <= 4096:
        raise AssertionError(length)
    parts = ask(binary, flash, [command(profile, part)
                                for part in range((length + 31) // 32)])
    content = bytearray()
    for part, group in enumerate(parts):
        if len(group) != 1:
            raise AssertionError(group)
        packet = bytes.fromhex(group[0])
        expected = min(32, length - part * 32)
        if packet[:6] != bytes([0xB6, 1, profile, part, 0, expected]) or \
                len(packet) != 10 + expected or \
                int.from_bytes(packet[6:10], "little") != checksum:
            raise AssertionError(packet)
        content.extend(packet[10:])
    if len(content) != length or zlib.crc32(content) != checksum:
        raise AssertionError("Profile content disagrees with the production CRC")
    return bytes(content)


class ProfileSnapshotVirtualTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build_dir = tempfile.TemporaryDirectory()
        cls.binary = Path(cls.build_dir.name) / "virtual-profile-snapshot"
        env = {**os.environ, "GCU_VIRTUAL_PROFILE_SNAPSHOT": "1"}
        subprocess.run(["sh", str(BUILD), str(cls.binary)], cwd=ROOT,
                       check=True, capture_output=True, text=True, env=env)

    @classmethod
    def tearDownClass(cls):
        cls.build_dir.cleanup()

    def test_all_four_profiles_are_stable_private_read_only_records(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            first = [snapshot(self.binary, flash, profile) for profile in range(4)]
            before_flash = hashlib.sha256(flash.read_bytes()).digest()
            second = [snapshot(self.binary, flash, profile) for profile in range(4)]
            self.assertEqual(first, second)
            self.assertEqual(hashlib.sha256(flash.read_bytes()).digest(), before_flash)
            self.assertEqual(len({len(value) for value in first}), 1)
            self.assertGreater(len(first[0]), 2048)

    def test_rename_changes_only_target_profile_and_survives_restart(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = [snapshot(self.binary, flash, profile) for profile in range(4)]
            replies = ask(self.binary, flash, ["R 07020200" + b"Saved profile".hex()] + ["T"] * 12)
            self.assertTrue(any(packet.startswith("070201040002") for group in replies
                                for packet in group))
            after = [snapshot(self.binary, flash, profile) for profile in range(4)]
            self.assertEqual(after[:2], before[:2])
            self.assertEqual(after[3], before[3])
            self.assertEqual(after[2][24:], before[2][24:])
            self.assertTrue(after[2].startswith(b"Saved profile\0"))

    def test_active_rename_ack_and_durable_readback_keep_other_records(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = [snapshot(self.binary, flash, profile) for profile in range(4)]
            info = ask(self.binary, flash, ["R 070000"])[0]
            self.assertEqual(len(info), 1)
            active = bytes.fromhex(info[0])[4]
            self.assertLess(active, 4)
            name = b"Native active"
            command = "R " + (bytes([7, 2, active, 0]) + name).hex()
            replies = ask(self.binary, flash, [command] + ["T"] * 12)
            ack = [bytes.fromhex(packet) for group in replies for packet in group
                   if packet.startswith("07020104")]
            self.assertEqual(len(ack), 1)
            self.assertEqual(ack[0][:6], bytes([7, 2, 1, 4, active, active]))
            self.assertEqual(ack[0][6:30], name.ljust(24, b"\0"))
            after = [snapshot(self.binary, flash, profile) for profile in range(4)]
            self.assertEqual(after[active][:24], name.ljust(24, b"\0"))
            self.assertEqual(after[active][24:], before[active][24:])
            for profile in range(4):
                if profile != active:
                    self.assertEqual(after[profile], before[profile])
            self.assertEqual(ask(self.binary, flash, [f"R 0700{active:02x}"])[0][0][:12],
                             bytes([7, 0, 1, 4, active, active]).hex())

    def test_inactive_copy_preserves_destination_name_and_active_slot(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            before = [snapshot(self.binary, flash, profile) for profile in range(4)]
            info = bytes.fromhex(ask(self.binary, flash, ["R 070000"])[0][0])
            active = info[4]
            source, target = [index for index in range(4) if index != active][:2]
            request = "R " + bytes([7, 3, target, source]).hex()
            replies = ask(self.binary, flash, [request] + ["T"] * 12)
            ack = [bytes.fromhex(packet) for group in replies for packet in group
                   if packet.startswith("07030104")]
            self.assertEqual(len(ack), 1)
            self.assertEqual(ack[0][:6], bytes([7, 3, 1, 4, active, target]))
            self.assertEqual(ack[0][6:30], before[target][:24])
            after = [snapshot(self.binary, flash, profile) for profile in range(4)]
            self.assertEqual(after[target], before[target][:24] + before[source][24:])
            for profile in range(4):
                if profile != target:
                    self.assertEqual(after[profile], before[profile])
            self.assertEqual(bytes.fromhex(ask(self.binary, flash,
                             [f"R 0700{target:02x}"])[0][0])[4], active)

    def test_interrupted_inactive_copy_retains_previous_record(self):
        for programmed in (0, 64):
            with self.subTest(programmed=programmed), tempfile.TemporaryDirectory() as temporary:
                flash = Path(temporary) / "flash.bin"
                before = [snapshot(self.binary, flash, profile) for profile in range(4)]
                active = bytes.fromhex(ask(self.binary, flash, ["R 070000"])[0][0])[4]
                source, target = [index for index in range(4) if index != active][:2]
                replies = ask(self.binary, flash,
                              [f"F {programmed}", "R " + bytes([7, 3, target, source]).hex()]
                              + ["T"] * 16)
                self.assertFalse(any(packet.startswith("07030104") for group in replies
                                     for packet in group))
                self.assertEqual(snapshot(self.binary, flash, target), before[target])

    def test_invalid_part_and_malformed_request_do_not_expose_data(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            reply = ask(self.binary, flash, [command(0, 0xFE)])[0]
            self.assertEqual(len(reply), 1)
            self.assertEqual(bytes.fromhex(reply[0])[:5], bytes([0xB6, 1, 0, 0xFE, 2]))
            self.assertEqual(ask(self.binary, flash, ["R b60104ff", "R b60200ff",
                                                       "R b60100ff00"]), [[], [], []])

    def test_interrupted_profile_write_retains_last_whole_record(self):
        for programmed in (0, 64):
            with self.subTest(programmed=programmed), tempfile.TemporaryDirectory() as temporary:
                flash = Path(temporary) / "flash.bin"
                before = snapshot(self.binary, flash, 2)
                replies = ask(self.binary, flash, [f"F {programmed}",
                                                   "R 07020200" + b"Torn profile".hex()]
                              + ["T"] * 16)
                self.assertFalse(any(packet.startswith("070201040002") for group in replies
                                     for packet in group))
                self.assertEqual(snapshot(self.binary, flash, 2), before)


if __name__ == "__main__":
    unittest.main()
