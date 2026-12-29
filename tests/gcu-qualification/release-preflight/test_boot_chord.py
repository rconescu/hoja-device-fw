"""Read-only contract for the external-button updater preflight."""

import hashlib
import importlib.util
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[3] / "scripts/gcu-boot-chord-preflight.py"
spec = importlib.util.spec_from_file_location("gcu_boot_chord", SCRIPT)
chord = importlib.util.module_from_spec(spec)
spec.loader.exec_module(chord)


class ReadOnlyLink:
    def __init__(self, boot, top):
        self.boot = boot
        self.top = top
        self.reads = []
        self.reboots = 0
        self.closes = 0

    def read(self, offset, length):
        self.reads.append((offset, length))
        return self.boot if offset == 0 else self.top

    def reboot(self):
        self.reboots += 1

    def close(self):
        self.closes += 1


class BootChordTest(unittest.TestCase):
    def setUp(self):
        self.boot = b"B" * 0x8000
        self.top = b"T" * 0x10000
        self.updater = SimpleNamespace(BOOT_SIZE=0x8000, TOP_OFFSET=0xF0000,
                                       FLASH_SIZE=0x100000)

    def test_protected_regions_are_double_read_without_write(self):
        link = ReadOnlyLink(self.boot, self.top)
        with patch.object(chord, "BOOT_SHA256", hashlib.sha256(self.boot).hexdigest()):
            chord.inspect_updater(link, self.updater)
        self.assertEqual(link.reads, [(0, 0x8000), (0xF0000, 0x10000)] * 2)
        self.assertEqual((link.reboots, link.closes), (1, 1))

    def test_mismatch_still_requests_normal_return(self):
        link = ReadOnlyLink(self.boot, self.top)
        with self.assertRaisesRegex(ValueError, "protected flash"):
            chord.inspect_updater(link, self.updater)
        self.assertEqual((link.reboots, link.closes), (1, 1))

    def test_changed_second_read_still_requests_normal_return(self):
        link = ReadOnlyLink(self.boot, self.top)
        original = link.read

        def changed(offset, length):
            value = original(offset, length)
            return b"X" * length if len(link.reads) == 4 else value

        link.read = changed
        with patch.object(chord, "BOOT_SHA256", hashlib.sha256(self.boot).hexdigest()):
            with self.assertRaisesRegex(ValueError, "protected flash"):
                chord.inspect_updater(link, self.updater)
        self.assertEqual((link.reboots, link.closes), (1, 1))

    def test_failed_flash_read_still_checks_normal_firmware_return(self):
        link = ReadOnlyLink(self.boot, self.top)
        observed = []
        preflight = SimpleNamespace(read_device_snapshot=lambda *args:
                                    observed.append(args[-1]) or (1798360006, 0xB005, (b"cfg",)))
        with self.assertRaisesRegex(ValueError, "protected flash"):
            chord.complete_probe(link, self.updater, preflight, Path("/owner"), {},
                                 (1798360006, 0xB005, (b"cfg",)))
        self.assertEqual(observed, [chord.PAIR])
        self.assertEqual((link.reboots, link.closes), (1, 1))


if __name__ == "__main__":
    unittest.main()
