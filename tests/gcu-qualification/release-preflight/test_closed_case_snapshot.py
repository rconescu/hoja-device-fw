"""Non-writing private backup of the installed GCU through HOJA update mode."""

import importlib.util
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


CAPTURE = load("gcu_closed_case_snapshot", "gcu-closed-case-snapshot.py")
SNAPSHOT = load("gcu_capture_snapshot", "gcu-config-snapshot.py")
UPDATER = load("gcu_capture_updater", "gcu-closed-shell-install.py")


class ReadOnlyLink:
    def __init__(self, boot, top):
        self.boot = boot
        self.top = top
        self.calls = []

    def read(self, offset, length):
        self.calls.append((offset, length))
        if offset == 0:
            return self.boot
        if offset == UPDATER.TOP_OFFSET:
            return self.top
        raise AssertionError("Unexpected flash address")


class ClosedCaseSnapshotTests(unittest.TestCase):
    def test_reviewed_current_pair_uses_exact_source_manifest(self):
        original = (CAPTURE.PAIR, CAPTURE.VERSION, CAPTURE.PACKAGE)
        try:
            CAPTURE.select_source("wake-grip-diagnostic-1798534803")
            self.assertEqual(CAPTURE.PAIR, "wake-grip-diagnostic-1798534803-b005")
            self.assertEqual(CAPTURE.VERSION, 1798534803)
            self.assertEqual(CAPTURE.PACKAGE,
                             "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534804")
            with self.assertRaises(ValueError):
                CAPTURE.select_source("unknown")
        finally:
            CAPTURE.PAIR, CAPTURE.VERSION, CAPTURE.PACKAGE = original

    def test_post_reboot_waits_for_normal_usb_but_rejects_identity_mismatch(self):
        attempts = []

        def late_snapshot(*_):
            attempts.append(1)
            if len(attempts) < 3:
                raise ValueError(CAPTURE.NORMAL_USB_NOT_READY)
            return (CAPTURE.VERSION, CAPTURE.RADIO, [])

        with patch.object(CAPTURE.time, "sleep") as sleep:
            self.assertEqual(CAPTURE.read_after_reboot(
                SimpleNamespace(read_device_snapshot=late_snapshot), None, None),
                (CAPTURE.VERSION, CAPTURE.RADIO, []))
        self.assertEqual(len(attempts), 3)
        self.assertEqual(sleep.call_count, 2)
        attempts.clear()

        def descriptor_then_ready(*_):
            attempts.append(1)
            if len(attempts) == 1:
                raise ValueError(CAPTURE.NORMAL_USB_DESCRIPTOR_PENDING)
            return (CAPTURE.VERSION, CAPTURE.RADIO, [])

        with patch.object(CAPTURE.time, "sleep") as sleep:
            CAPTURE.read_after_reboot(SimpleNamespace(
                read_device_snapshot=descriptor_then_ready), None, None)
        self.assertEqual(len(attempts), 2)
        sleep.assert_called_once()
        with self.assertRaisesRegex(ValueError, "firmware does not match"):
            CAPTURE.read_after_reboot(SimpleNamespace(
                read_device_snapshot=lambda *_: (_ for _ in ()).throw(
                    ValueError("Attached controller firmware does not match"))), None, None)
        with patch.object(CAPTURE.time, "monotonic", side_effect=(0, 16)), \
                patch.object(CAPTURE.time, "sleep") as sleep:
            with self.assertRaisesRegex(ValueError, "Connect exactly one"):
                CAPTURE.read_after_reboot(SimpleNamespace(
                    read_device_snapshot=lambda *_: (_ for _ in ()).throw(
                        ValueError(CAPTURE.NORMAL_USB_NOT_READY))), None, None)
            sleep.assert_not_called()

    def test_reads_both_protected_regions_twice_and_rejects_change(self):
        boot = b"B" * UPDATER.BOOT_SIZE
        top = b"T" * (UPDATER.FLASH_SIZE - UPDATER.TOP_OFFSET)
        verifier = SimpleNamespace(BOOT_SIZE=UPDATER.BOOT_SIZE,
                                   TOP_OFFSET=UPDATER.TOP_OFFSET,
                                   FLASH_SIZE=UPDATER.FLASH_SIZE,
                                   verify_installed_bootloader=lambda value:
                                   self.assertEqual(value, boot))
        link = ReadOnlyLink(boot, top)
        self.assertEqual(CAPTURE.checked_flash_reads(link, verifier), (boot, top))
        self.assertEqual(link.calls, [(0, len(boot)), (0, len(boot)),
                                      (UPDATER.TOP_OFFSET, len(top)),
                                      (UPDATER.TOP_OFFSET, len(top))])

        class ChangingTop(ReadOnlyLink):
            def read(self, offset, length):
                value = super().read(offset, length)
                return value[:-1] + b"X" if offset and self.calls.count((offset, length)) == 2 else value

        with self.assertRaisesRegex(ValueError, "Private flash changed"):
            CAPTURE.checked_flash_reads(ChangingTop(boot, top), verifier)

    def test_private_capture_is_atomic_and_contains_no_public_pairing_data(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            output = root / "current-private-backup"
            sizes = (4,) * 9
            blocks = [bytes((index,)) * 4 for index in range(9)]
            boot = b"B" * UPDATER.BOOT_SIZE
            top = b"T" * (UPDATER.FLASH_SIZE - UPDATER.TOP_OFFSET)
            verifier = SimpleNamespace(BOOT_SIZE=UPDATER.BOOT_SIZE,
                                       TOP_OFFSET=UPDATER.TOP_OFFSET,
                                       FLASH_SIZE=UPDATER.FLASH_SIZE,
                                       private_file=UPDATER.private_file,
                                       verify_installed_bootloader=lambda value:
                                       self.assertEqual(value, boot))
            receipt = CAPTURE.save_private_capture(output, root, SNAPSHOT, verifier,
                                                   blocks, boot, top, (2, (3, 4)), sizes)
            self.assertEqual(receipt["capture_route"],
                             "working-application-HOJA-USB-updater")
            self.assertEqual((output / "rp2040-top-64k.bin").read_bytes(), top)
            self.assertEqual((output / "rp2040-bootloader-32k.bin").read_bytes(), boot)
            self.assertEqual((output / "rp2040-bootloader-32k.bin.sha256").read_text(),
                             receipt["bootloader_sha256"] + "\n")
            self.assertEqual(SNAPSHOT.verify_private_snapshot(output, sizes)["rp2040"],
                             CAPTURE.VERSION)
            self.assertEqual(json.loads((output / "recovery-capture.json").read_text()), receipt)
            self.assertEqual((output / "rp2040-top-64k.bin").stat().st_mode & 0o777, 0o600)
            self.assertEqual((output / "rp2040-bootloader-32k.bin").stat().st_mode & 0o777, 0o600)
            self.assertEqual(output.stat().st_mode & 0o777, 0o700)
            self.assertEqual(list(root.glob(".gcu-private-capture-*")), [])
            with self.assertRaisesRegex(ValueError, "fresh direct child"):
                CAPTURE.save_private_capture(output, root, SNAPSHOT, verifier,
                                             blocks, boot, top, (2, (3, 4)), sizes)

    def test_bad_boot_or_incomplete_top_never_publishes_backup(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            output = root / "private"
            sizes = (4,) * 9
            blocks = [b"A" * 4] * 9
            boot = b"B" * UPDATER.BOOT_SIZE
            top = b"T" * (UPDATER.FLASH_SIZE - UPDATER.TOP_OFFSET)
            verifier = SimpleNamespace(BOOT_SIZE=UPDATER.BOOT_SIZE,
                                       TOP_OFFSET=UPDATER.TOP_OFFSET,
                                       FLASH_SIZE=UPDATER.FLASH_SIZE,
                                       private_file=UPDATER.private_file,
                                       verify_installed_bootloader=lambda value:
                                       self.assertEqual(value, boot))
            with self.assertRaisesRegex(ValueError, "Incomplete"):
                CAPTURE.save_private_capture(output, root, SNAPSHOT, verifier,
                                             blocks, boot, top[:-1], (2, (3,)), sizes)
            self.assertFalse(output.exists())
            self.assertEqual(list(root.glob(".gcu-private-capture-*")), [])
            with self.assertRaises(AssertionError):
                CAPTURE.save_private_capture(output, root, SNAPSHOT, verifier,
                                             blocks, b"C" * len(boot), top,
                                             (2, (3,)), sizes)
            self.assertFalse(output.exists())

    def test_rejects_output_inside_public_checkout(self):
        output = ROOT / "do-not-create-private-capture"
        with self.assertRaisesRegex(ValueError, "fresh direct child"):
            CAPTURE.save_private_capture(output, ROOT, SNAPSHOT, UPDATER,
                                         [], b"", b"", (2, (3,)), ())


if __name__ == "__main__":
    unittest.main()
