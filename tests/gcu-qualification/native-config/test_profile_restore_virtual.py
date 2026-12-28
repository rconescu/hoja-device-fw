"""Exercise the opt-in inactive-profile writer through production WebUSB and flash."""

from pathlib import Path
import os
import subprocess
import tempfile
import unittest
import zlib

from test_profile_snapshot_virtual import BUILD, ROOT, ask, snapshot


TOKEN = 0x12345678


def packet(payload):
    return "R " + payload.hex()


def begin(profile, current, target, old_crc=None):
    crc = zlib.crc32(current) if old_crc is None else old_crc
    return packet(bytes([0xB7, 1, 0, profile]) + TOKEN.to_bytes(4, "little") +
                  len(target).to_bytes(2, "little") + crc.to_bytes(4, "little") +
                  zlib.crc32(target).to_bytes(4, "little"))


def chunks(profile, target):
    return [packet(bytes([0xB7, 1, 1, profile]) + TOKEN.to_bytes(4, "little") +
                   bytes([index, len(part)]) + part)
            for index, start in enumerate(range(0, len(target), 32))
            for part in (target[start:start + 32],)]


def end(op, profile):
    return packet(bytes([0xB7, 1, op, profile]) + TOKEN.to_bytes(4, "little"))


def status(group, op, profile, code):
    expected = bytes([0xB7, 1, op, code, profile])
    assert len(group) == 1 and bytes.fromhex(group[0])[:5] == expected, group
    assert bytes.fromhex(group[0])[6:] == TOKEN.to_bytes(4, "little"), group


class ProfileRestoreVirtualTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build_dir = tempfile.TemporaryDirectory()
        cls.binary = Path(cls.build_dir.name) / "virtual-profile-restore"
        env = {**os.environ, "GCU_VIRTUAL_PROFILE_SNAPSHOT": "1",
               "GCU_VIRTUAL_PROFILE_RESTORE": "1"}
        subprocess.run(["sh", str(BUILD), str(cls.binary)], cwd=ROOT,
                       check=True, capture_output=True, text=True, env=env)

    @classmethod
    def tearDownClass(cls):
        cls.build_dir.cleanup()

    def test_inactive_profile_restores_atomically_and_preserves_active(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            active = snapshot(self.binary, flash, 0)
            current = snapshot(self.binary, flash, 2)
            target = b"Restored profile".ljust(24, b"\0") + current[24:]
            commands = ["W", begin(2, current, target), *chunks(2, target),
                        end(2, 2), "T", "W"]
            replies = ask(self.binary, flash, commands)
            status(replies[1], 0, 2, 0)
            for index, group in enumerate(replies[2:-3], 1):
                status(group, 1, 2, 0)
                self.assertEqual(bytes.fromhex(group[0])[5], index)
            self.assertEqual(replies[-3], [])  # COMMIT cannot answer before flash.
            status(replies[-2], 2, 2, 0)
            self.assertEqual(int(replies[-1][0].split()[1]),
                             int(replies[0][0].split()[1]) + 1)
            self.assertEqual(snapshot(self.binary, flash, 2), target)
            self.assertEqual(snapshot(self.binary, flash, 0), active)

            same = ask(self.binary, flash, ["W", begin(2, target, target),
                                            *chunks(2, target), end(2, 2), "T", "W"])
            status(same[-2], 2, 2, 0)
            self.assertEqual(same[0], same[-1])  # A no-op does not wear flash.

    def test_stale_active_incomplete_and_aborted_requests_never_write(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            current = snapshot(self.binary, flash, 2)
            active = snapshot(self.binary, flash, 0)
            target = b"Another profile".ljust(24, b"\0") + current[24:]
            rejected = ask(self.binary, flash, [begin(0, active, active),
                begin(2, current, target, old_crc=zlib.crc32(current) ^ 1), "W"])
            status(rejected[0], 0, 0, 1)
            status(rejected[1], 0, 2, 1)

            incomplete = ask(self.binary, flash, [begin(2, current, target),
                chunks(2, target)[0], end(2, 2), end(3, 2), "T", "W"])
            status(incomplete[0], 0, 2, 0)
            status(incomplete[2], 2, 2, 3)
            status(incomplete[3], 3, 2, 0)
            self.assertEqual(incomplete[4], [])
            self.assertEqual(snapshot(self.binary, flash, 2), current)

    def test_interrupted_flash_write_retains_previous_whole_profile(self):
        for programmed in (0, 64, 256):
            with self.subTest(programmed=programmed), tempfile.TemporaryDirectory() as temporary:
                flash = Path(temporary) / "flash.bin"
                current = snapshot(self.binary, flash, 2)
                target = b"Torn profile".ljust(24, b"\0") + current[24:]
                replies = ask(self.binary, flash, [f"F {programmed}", begin(2, current, target),
                                                   *chunks(2, target), end(2, 2), "T"])
                self.assertEqual(replies[-2], [])
                status(replies[-1], 2, 2, 5)
                self.assertEqual(snapshot(self.binary, flash, 2), current)

    def test_changed_record_and_bad_payload_crc_fail_without_restore(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            current = snapshot(self.binary, flash, 2)
            target = b"From archive".ljust(24, b"\0") + current[24:]
            changed_parts = chunks(2, target)
            bad_first = bytearray.fromhex(changed_parts[0][2:])
            bad_first[-1] ^= 1
            changed_parts[0] = packet(bad_first)
            bad_crc = ask(self.binary, flash, [begin(2, current, target),
                                               *changed_parts, end(2, 2), "W"])
            status(bad_crc[-2], 2, 2, 4)
            self.assertEqual(snapshot(self.binary, flash, 2), current)

            # An HHL rename during staging changes the target record; the
            # queued commit must compare the old CRC again on the task core.
            commands = [begin(2, current, target), *chunks(2, target),
                        "R 07020200" + b"New HHL name".hex(), *(["T"] * 8),
                        end(2, 2), "T"]
            stale = ask(self.binary, flash, commands)
            status(stale[0], 0, 2, 0)
            self.assertEqual(stale[-2], [])
            status(stale[-1], 2, 2, 3)
            self.assertTrue(snapshot(self.binary, flash, 2).startswith(b"New HHL name\0"))

    def test_abandoned_stage_expires_without_flash_write(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            current = snapshot(self.binary, flash, 2)
            target = b"Expired stage".ljust(24, b"\0") + current[24:]
            replies = ask(self.binary, flash, ["W", begin(2, current, target),
                                               *(["T"] * 2000), end(2, 2), "W"])
            status(replies[1], 0, 2, 0)
            status(replies[-2], 2, 2, 1)
            self.assertEqual(replies[0], replies[-1])
            self.assertEqual(snapshot(self.binary, flash, 2), current)

    def test_reconnected_same_usb_sink_cannot_commit_prior_stage(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            current = snapshot(self.binary, flash, 2)
            target = b"Prior session".ljust(24, b"\0") + current[24:]
            replies = ask(self.binary, flash, ["W", begin(2, current, target),
                       *chunks(2, target), end(2, 2), "J", "T", "W"])
            status(replies[1], 0, 2, 0)
            self.assertEqual(replies[-4], [])  # COMMIT queues a task write.
            self.assertEqual(replies[-2], [])  # New session gets no old ACK.
            self.assertEqual(replies[0], replies[-1])
            self.assertEqual(snapshot(self.binary, flash, 2), current)

            # Reusing the same token after reconnect is a fresh transaction.
            retried = ask(self.binary, flash, [begin(2, current, target),
                           *chunks(2, target), end(2, 2), "T"])
            status(retried[0], 0, 2, 0)
            status(retried[-1], 2, 2, 0)
            self.assertEqual(snapshot(self.binary, flash, 2), target)

    def test_malformed_and_repeated_parts_do_not_commit(self):
        with tempfile.TemporaryDirectory() as temporary:
            flash = Path(temporary) / "flash.bin"
            current = snapshot(self.binary, flash, 2)
            target = b"Boundary".ljust(24, b"\0") + current[24:]
            wrong_length = bytearray.fromhex(begin(2, current, target)[2:])
            wrong_length[8] ^= 1
            zero_token = bytearray.fromhex(begin(2, current, target)[2:])
            zero_token[4:8] = b"\0" * 4
            first_part = chunks(2, target)[0]
            replies = ask(self.binary, flash, ["W", packet(wrong_length), packet(zero_token),
                                               "R b701000400000000", begin(2, current, target),
                                               first_part, first_part, end(3, 2), "T", "W"])
            status(replies[1], 0, 2, 1)
            self.assertEqual(bytes.fromhex(replies[2][0])[3], 1)
            self.assertEqual(replies[3], [])  # Wrong profile index is ignored.
            status(replies[4], 0, 2, 0)
            status(replies[5], 1, 2, 0)
            status(replies[6], 1, 2, 3)
            status(replies[7], 3, 2, 0)
            self.assertEqual(replies[0], replies[-1])
            self.assertEqual(snapshot(self.binary, flash, 2), current)


if __name__ == "__main__":
    unittest.main()
