import importlib.util
import hashlib
from pathlib import Path
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-turbo-settings.py"
SPEC = importlib.util.spec_from_file_location("gcu_turbo_settings", SOURCE)
TURBO = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(TURBO)


def settings():
    return bytes((0xB3, 1, 0, 0, 0, 0, 0, 0,
                  1, 50, 100, 0, 0, 0, 0, 0,
                  0, 0, 0, 0))


class FakeUSB:
    def __init__(self, image):
        self.image = image
        self.reply = b""
        self.writes = 0
        self.reject = False
        self.reject_after = None

    def write(self, packet):
        if packet == bytes((0xB3, 1, 0)):
            self.reply = self.image + bytes(44)
        elif len(packet) == 8 and packet[:3] == bytes((0xB3, 1, 1)):
            self.writes += 1
            profile = packet[3]
            rejected = self.reject or (self.reject_after is not None and
                                       self.writes > self.reject_after)
            if not rejected:
                data = bytearray(self.image)
                data[4 + 4 * profile:8 + 4 * profile] = packet[4:8]
                self.image = bytes(data)
            self.reply = bytes((0xB3, 1, 1, 3 if rejected else 0, profile)) + bytes(59)
        else:
            raise AssertionError("Unexpected WebUSB command")

    def read(self):
        reply = self.reply
        self.reply = b""
        return reply


class TurboSettingsTests(unittest.TestCase):
    def test_backup_and_integrity(self):
        image = settings()
        data = TURBO.make_backup(1798120020, 0xB005, image)
        self.assertEqual(TURBO.verify_backup(data), (1798120020, 0xB005, image))
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "private.gctb"
            TURBO.write_private(path, data)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            with self.assertRaisesRegex(ValueError, "private backup path"):
                TURBO.write_private(path, data)
        self.assertFalse(TURBO.private_path_allowed(SOURCE.parent / "private.gctb"))
        changed = bytearray(data)
        changed[14] ^= 1
        with self.assertRaisesRegex(ValueError, "integrity"):
            TURBO.verify_backup(changed)
        with self.assertRaisesRegex(ValueError, "Invalid turbo setting"):
            TURBO.parse_reply(bytes((0xB3, 1, 0, 0, 1)) + image[5:])

    def test_read_restore_and_failure(self):
        usb = FakeUSB(settings())
        self.assertEqual(TURBO.read_consistent(usb), settings())
        expected = bytearray(settings())
        expected[12:16] = bytes((2, 50, 40, 0))
        self.assertEqual(TURBO.restore_settings(usb, bytes(expected)), [2])
        self.assertEqual(usb.writes, 1)
        self.assertEqual(TURBO.restore_settings(usb, bytes(expected)), [])
        usb.reject = True
        with self.assertRaisesRegex(ValueError, "write failed"):
            TURBO.restore_settings(usb, settings())
        self.assertEqual(usb.image, bytes(expected))

        # An interrupted sequence can leave earlier profile writes durable.
        # A fresh compare identifies the partial state; a retry is idempotent.
        usb = FakeUSB(settings())
        usb.reject_after = 1
        two_changes = bytearray(settings())
        two_changes[8:12] = bytes((1, 50, 40, 0))
        two_changes[12:16] = bytes((2, 50, 40, 0))
        with self.assertRaisesRegex(ValueError, "write failed"):
            TURBO.restore_settings(usb, bytes(two_changes))
        self.assertEqual(usb.image[8:12], two_changes[8:12])
        self.assertNotEqual(usb.image[12:16], two_changes[12:16])
        usb.reject_after = None
        self.assertEqual(TURBO.restore_settings(usb, bytes(two_changes)), [2])

    def test_toggle_backup_remains_bounded_and_restoreable(self):
        image = bytearray(settings())
        image[8] = 0x11
        self.assertEqual(TURBO.parse_reply(bytes(image)), bytes(image))
        backup = TURBO.make_backup(1798120020, 0xB005, bytes(image))
        self.assertEqual(TURBO.verify_backup(backup)[2], bytes(image))
        usb = FakeUSB(settings())
        self.assertEqual(TURBO.restore_settings(usb, bytes(image)), [1])
        self.assertEqual(TURBO.read_consistent(usb), bytes(image))
        image[8] = 0x10
        with self.assertRaisesRegex(ValueError, "Invalid turbo setting"):
            TURBO.parse_reply(bytes(image))

    def test_reader_must_match_pinned_manifest(self):
        with tempfile.TemporaryDirectory() as temporary:
            kit = Path(temporary)
            reader = kit / "tools/calibration.py"
            reader.parent.mkdir()
            reader.write_text("# offline fixture\n")
            digest = hashlib.sha256(reader.read_bytes()).hexdigest()
            manifest = kit / "SHA256SUMS"
            manifest.write_text(f"{digest}  tools/calibration.py\n")
            anchor = hashlib.sha256(manifest.read_bytes()).hexdigest()
            self.assertEqual(TURBO.verified_kit_reader(kit, anchor), reader)
            reader.write_text("# tampered\n")
            with self.assertRaisesRegex(ValueError, "failed integrity"):
                TURBO.verified_kit_reader(kit, anchor)


if __name__ == "__main__":
    unittest.main()
