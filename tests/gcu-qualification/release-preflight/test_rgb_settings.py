import importlib.util
from pathlib import Path
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-rgb-settings.py"
SPEC = importlib.util.spec_from_file_location("gcu_rgb_settings", SOURCE)
RGB = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RGB)


def rule(color):
    return (1).to_bytes(4, "little") + bytes(4) + color.to_bytes(4, "little") + \
           bytes((0xFF, 10, 0x0F, 0))


class FakeUSB:
    def __init__(self, rules):
        self.rules = list(rules)
        self.reply = b""
        self.writes = 0
        self.reject_after = None

    def write(self, packet):
        assert packet[:2] == bytes((0xB4, 1))
        op = packet[2]
        if op == 0 and len(packet) == 3:
            self.reply = bytes((0xB4, 1, 0, 0, len(self.rules)))
        elif op == 1 and len(packet) == 4:
            index = packet[3]
            self.reply = bytes((0xB4, 1, 1, 0, index)) + self.rules[index]
        elif op in (2, 3):
            self.writes += 1
            index = packet[3]
            rejected = self.reject_after is not None and self.writes > self.reject_after
            if not rejected:
                if op == 2:
                    if index == len(self.rules):
                        self.rules.append(packet[4:20])
                    else:
                        self.rules[index] = packet[4:20]
                else:
                    self.rules.pop(index)
            self.reply = bytes((0xB4, 1, op, 3 if rejected else 0, index))
        else:
            raise AssertionError("Unexpected RGB command")

    def read(self):
        reply = self.reply
        self.reply = b""
        return reply


class RGBSettingsTests(unittest.TestCase):
    def test_backup_validation_and_private_file(self):
        rules = (rule(0x123456), rule(0xABCDEF))
        backup = RGB.make_backup(1798120021, 0xB005, rules)
        self.assertEqual(RGB.verify_backup(backup), (1798120021, 0xB005, rules))
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "private.gcrb"
            RGB.write_private(path, backup)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            with self.assertRaisesRegex(ValueError, "private backup path"):
                RGB.write_private(path, backup)
        self.assertFalse(RGB.private_path_allowed(SOURCE.parent / "private.gcrb"))
        with self.assertRaisesRegex(ValueError, "integrity"):
            RGB.verify_backup(backup[:-1] + bytes((backup[-1] ^ 1,)))
        with self.assertRaisesRegex(ValueError, "Invalid RGB rule"):
            RGB.make_backup(1798120021, 0xB005, (bytes(16),))

    def test_restore_idempotence_and_interrupted_retry(self):
        usb = FakeUSB((rule(0x123456), rule(0x111111)))
        expected = (rule(0x123456), rule(0xABCDEF), rule(0x222222))
        self.assertEqual(RGB.read_consistent(usb), tuple(usb.rules))
        usb.reject_after = 1
        with self.assertRaisesRegex(ValueError, "failed"):
            RGB.restore_rules(usb, expected)
        self.assertEqual(tuple(usb.rules), expected[:2])
        usb.reject_after = None
        self.assertEqual(RGB.restore_rules(usb, expected), 1)
        self.assertEqual(RGB.restore_rules(usb, expected), 0)
        self.assertEqual(RGB.restore_rules(usb, (rule(0x123456),)), 2)
        self.assertEqual(tuple(usb.rules), (rule(0x123456),))

    def test_invalid_or_future_schema_stops_before_write(self):
        usb = FakeUSB((rule(0x123456),))
        usb.reply = b""
        original_write = usb.write

        def future_header(packet):
            original_write(packet)
            if packet == bytes((0xB4, 1, 0)):
                usb.reply = bytes((0xB4, 1, 0, 3, 0))

        usb.write = future_header
        with self.assertRaisesRegex(ValueError, "status 3"):
            RGB.restore_rules(usb, ())
        self.assertEqual(usb.writes, 0)


if __name__ == "__main__":
    unittest.main()
