import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-sequence-settings.py"
SPEC = importlib.util.spec_from_file_location("gcu_sequence_settings", SOURCE)
SEQUENCE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SEQUENCE)


def disabled(profile):
    return bytes((0xB5, 1, 0, 0, profile)) + bytes(36)


def enabled(profile, mask=2):
    return (bytes((0xB5, 1, 0, 0, profile, 9, 1, 0, 0,
                   mask, 0, 100, 0)) + bytes(28))


class FakeUSB:
    def __init__(self, replies, version=1):
        self.replies = list(replies)
        self.version = version
        self.reply = b""
        self.writes = 0
        self.reject_after = None

    def write(self, packet):
        if len(packet) == 4 and packet[0] == 0xB5 and packet[2] == 0 and \
                packet[1] > self.version:
            self.reply = bytes((0xB5, packet[1], 0, 1, packet[3])) + bytes(59)
        elif len(packet) == 4 and packet[:3] == bytes((0xB5, self.version, 0)):
            self.reply = self.replies[packet[3]] + bytes(23)
        elif len(packet) == 40 and packet[:3] == bytes((0xB5, self.version, 1)):
            self.writes += 1
            profile = packet[3]
            rejected = self.reject_after is not None and self.writes > self.reject_after
            if not rejected:
                self.replies[profile] = bytes((0xB5, self.version, 0, 0, profile)) + packet[4:]
            self.reply = bytes((0xB5, self.version, 1, 3 if rejected else 0, profile)) + bytes(59)
        else:
            raise AssertionError("Unexpected sequence request")

    def read(self):
        reply, self.reply = self.reply, b""
        return reply


class SequenceSettingsTests(unittest.TestCase):
    def test_switch_button_v4_is_version_bound(self):
        off = tuple(bytes((0xB5, 4, 0, 0, profile)) + bytes(36)
                    for profile in range(4))
        macro = bytes((0xB5, 4, 0, 0, 1, 8, 1, 4, 0, 2, 0, 80, 0)) + bytes(28)
        expected = (off[0], macro, off[2], off[3])
        self.assertTrue(SEQUENCE.valid_sequence(macro[5:], 1, 4))
        self.assertFalse(SEQUENCE.valid_sequence(macro[5:], 1, 3))
        invalid = bytearray(macro)
        invalid[5] = 10  # Analog trigger stages are excluded as triggers.
        self.assertFalse(SEQUENCE.valid_sequence(invalid[5:], 1, 4))
        backup = SEQUENCE.make_backup(123, 0xB005, expected)
        self.assertEqual(SEQUENCE.verify_backup(backup)[2], expected)
        usb = FakeUSB(off, version=4)
        self.assertEqual(SEQUENCE.read_consistent(usb), off)
        self.assertEqual(SEQUENCE.restore_settings(usb, expected), [1])
        self.assertEqual(SEQUENCE.read_consistent(usb), expected)

    def test_single_button_v3_is_version_bound(self):
        off = tuple(bytes((0xB5, 3, 0, 0, profile)) + bytes(36)
                    for profile in range(4))
        macro = bytes((0xB5, 3, 0, 0, 1, 1, 1, 3, 0, 2, 0, 80, 0)) + bytes(28)
        expected = (off[0], macro, off[2], off[3])
        self.assertTrue(SEQUENCE.valid_sequence(macro[5:], 1, 3))
        self.assertFalse(SEQUENCE.valid_sequence(macro[5:], 1, 2))
        backup = SEQUENCE.make_backup(123, 0xB005, expected)
        self.assertEqual(backup[4], 3)
        self.assertEqual(SEQUENCE.verify_backup(backup)[2], expected)
        usb = FakeUSB(off, version=3)
        self.assertEqual(SEQUENCE.read_consistent(usb), off)
        self.assertEqual(SEQUENCE.restore_settings(usb, expected), [1])
        self.assertEqual(SEQUENCE.read_consistent(usb), expected)

    def test_extended_backup_and_restore_are_version_bound(self):
        off = tuple(bytes((0xB5, 2, 0, 0, profile)) + bytes(36)
                    for profile in range(4))
        macro = (bytes((0xB5, 2, 0, 0, 1, 9, 1, 2, 0, 0, 1, 80, 0)) + bytes(28))
        expected = (off[0], macro, off[2], off[3])
        backup = SEQUENCE.make_backup(123, 0xB005, expected)
        self.assertEqual(backup[4], 2)
        self.assertEqual(SEQUENCE.verify_backup(backup)[2], expected)
        usb = FakeUSB(off, version=2)
        self.assertEqual(SEQUENCE.read_consistent(usb), off)
        self.assertEqual(SEQUENCE.restore_settings(usb, expected), [1])
        self.assertEqual(SEQUENCE.read_consistent(usb), expected)
        with self.assertRaisesRegex(ValueError, "protocol version"):
            SEQUENCE.restore_settings(usb, tuple(disabled(i) for i in range(4)))
        self.assertEqual(usb.writes, 1)
        bad = bytearray(macro)
        bad[10] = 0x10  # System button bit 12 is forbidden.
        with self.assertRaisesRegex(ValueError, "invalid face sequence"):
            SEQUENCE.parse_reply(bad, 1)

    def test_backup_validation_and_permissions(self):
        replies = (disabled(0), enabled(1), disabled(2), disabled(3))
        data = SEQUENCE.make_backup(1798120023, 0xB005, replies)
        self.assertEqual(SEQUENCE.verify_backup(data), (1798120023, 0xB005, replies))
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "private.gcsq"
            SEQUENCE.write_private(path, data)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            with self.assertRaisesRegex(ValueError, "private backup path"):
                SEQUENCE.write_private(path, data)
        self.assertFalse(SEQUENCE.private_path_allowed(SOURCE.parent / "private.gcsq"))
        changed = bytearray(data)
        changed[23] ^= 1
        with self.assertRaisesRegex(ValueError, "integrity"):
            SEQUENCE.verify_backup(changed)
        with self.assertRaisesRegex(ValueError, "invalid face sequence"):
            SEQUENCE.parse_reply(enabled(0), 0)
        with self.assertRaisesRegex(ValueError, "invalid face sequence"):
            SEQUENCE.parse_reply(enabled(1)[:-1] + b"\x01", 1)

    def test_read_restore_interrupted_retry(self):
        initial = (disabled(0), disabled(1), disabled(2), disabled(3))
        usb = FakeUSB(initial)
        self.assertEqual(SEQUENCE.read_consistent(usb), initial)
        expected = (disabled(0), enabled(1), enabled(2, mask=4), disabled(3))
        usb.reject_after = 1
        with self.assertRaisesRegex(ValueError, "write failed"):
            SEQUENCE.restore_settings(usb, expected)
        self.assertEqual(usb.replies[1], expected[1])
        self.assertNotEqual(usb.replies[2], expected[2])
        usb.reject_after = None
        self.assertEqual(SEQUENCE.restore_settings(usb, expected), [2])
        self.assertEqual(SEQUENCE.restore_settings(usb, expected), [])

    def test_reader_requires_pinned_manifest(self):
        with tempfile.TemporaryDirectory() as temporary:
            kit = Path(temporary)
            reader = kit / "tools/calibration.py"
            reader.parent.mkdir()
            reader.write_text("# fixture\n")
            manifest = kit / "SHA256SUMS"
            manifest.write_text(f"{hashlib.sha256(reader.read_bytes()).hexdigest()}  tools/calibration.py\n")
            anchor = hashlib.sha256(manifest.read_bytes()).hexdigest()
            self.assertEqual(SEQUENCE.verified_kit_reader(kit, anchor), reader)
            reader.write_text("# changed\n")
            with self.assertRaisesRegex(ValueError, "failed integrity"):
                SEQUENCE.verified_kit_reader(kit, anchor)


if __name__ == "__main__":
    unittest.main()
