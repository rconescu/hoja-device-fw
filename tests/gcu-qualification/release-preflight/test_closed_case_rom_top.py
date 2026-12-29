"""Offline checks for the closed-case full top-area ROM read path."""

import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ROM = load("gcu_closed_rom_top", "gcu-closed-case-rom-top.py")
SNAPSHOT = load("gcu_rom_top_snapshot_test", "gcu-config-snapshot.py")


class ClosedCaseRomTopTests(unittest.TestCase):
    def test_private_capture_binds_pair_port_and_complete_top(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            capture = root / "private"
            blocks = [bytes((index,)) * 4 for index in range(9)]
            sizes = (4,) * 9
            SNAPSHOT.write_private_snapshot(capture, blocks, ROM.VERSION, ROM.RADIO, sizes)
            top = b"T" * ROM.TOP_SIZE
            digest = hashlib.sha256(top).hexdigest()
            (capture / "rp2040-top-64k.bin").write_bytes(top)
            (capture / "rp2040-top-64k.bin.sha256").write_text(digest + "\n")
            (capture / "recovery-capture.json").write_text(json.dumps({
                "schema": 1, "source_pair": ROM.PAIR, "rp2040": ROM.VERSION,
                "esp32": ROM.RADIO, "private_top_sha256": digest,
                "usb_bus": 2, "usb_ports": [3, 4],
            }))
            for name in ("rp2040-top-64k.bin", "rp2040-top-64k.bin.sha256",
                         "recovery-capture.json"):
                (capture / name).chmod(0o600)
            self.assertEqual(ROM.verified_snapshot(capture, root, SNAPSHOT, sizes),
                             (top, (2, (3, 4)), tuple(blocks)))
            (capture / "rp2040-top-64k.bin.sha256").write_text("0" * 64 + "\n")
            with self.assertRaisesRegex(ValueError, "integrity"):
                ROM.verified_snapshot(capture, root, SNAPSHOT, sizes)

    def test_new_capture_validates_exact_private_bootloader(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            capture = root / "private"
            blocks = [bytes((index,)) * 4 for index in range(9)]
            sizes = (4,) * 9
            SNAPSHOT.write_private_snapshot(capture, blocks, ROM.VERSION, ROM.RADIO, sizes)
            top = b"T" * ROM.TOP_SIZE
            boot = b"B" * 0x8000
            top_hash = hashlib.sha256(top).hexdigest()
            boot_hash = hashlib.sha256(boot).hexdigest()
            files = {
                "rp2040-top-64k.bin": top,
                "rp2040-top-64k.bin.sha256": (top_hash + "\n").encode(),
                "rp2040-bootloader-32k.bin": boot,
                "rp2040-bootloader-32k.bin.sha256": (boot_hash + "\n").encode(),
                "recovery-capture.json": json.dumps({
                    "schema": 1, "source_pair": ROM.PAIR, "rp2040": ROM.VERSION,
                    "esp32": ROM.RADIO, "private_top_sha256": top_hash,
                    "bootloader_sha256": boot_hash,
                    "usb_bus": 2, "usb_ports": [3, 4],
                }).encode(),
            }
            for name, data in files.items():
                path = capture / name
                path.write_bytes(data)
                path.chmod(0o600)
            self.assertEqual(ROM.verified_snapshot(capture, root, SNAPSHOT, sizes)[0], top)
            (capture / "rp2040-bootloader-32k.bin").write_bytes(b"X" * 0x8000)
            with self.assertRaisesRegex(ValueError, "bootloader.*integrity"):
                ROM.verified_snapshot(capture, root, SNAPSHOT, sizes)
            (capture / "rp2040-bootloader-32k.bin").write_bytes(boot)
            (capture / "rp2040-bootloader-32k.bin.sha256").unlink()
            with self.assertRaisesRegex(ValueError, "bootloader.*missing"):
                ROM.verified_snapshot(capture, root, SNAPSHOT, sizes)

    def test_double_rom_read_rejects_short_or_changed_data_and_uses_save_only(self):
        device = SimpleNamespace(bus=2, address=9)
        with tempfile.TemporaryDirectory() as directory:
            calls = []
            first = b"A" * ROM.TOP_SIZE
            second = b"A" * ROM.TOP_SIZE

            def run(command, **_):
                calls.append(command)
                Path(command[5]).write_bytes(first if len(calls) == 1 else second)
                self.assertEqual(Path(command[5]).stat().st_mode & 0o777, 0o600)
                return SimpleNamespace(returncode=0)

            with patch.object(ROM.subprocess, "run", side_effect=run):
                self.assertEqual(ROM.read_top_twice("picotool", device, Path(directory)), first)
            self.assertEqual(len(calls), 2)
            self.assertTrue(all(command[1] == "save" and command[2] == "-r"
                                for command in calls))
            self.assertEqual(list(Path(directory).glob(".gcu-rom-top-*")), [])
            calls.clear()
            second = b"B" * ROM.TOP_SIZE
            with patch.object(ROM.subprocess, "run", side_effect=run):
                with self.assertRaisesRegex(ValueError, "disagreed"):
                    ROM.read_top_twice("picotool", device, Path(directory))
            calls.clear()
            second = b"B"
            with patch.object(ROM.subprocess, "run", side_effect=run):
                with self.assertRaisesRegex(ValueError, "incomplete"):
                    ROM.read_top_twice("picotool", device, Path(directory))


if __name__ == "__main__":
    unittest.main()
