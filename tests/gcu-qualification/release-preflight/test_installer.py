"""The exact local radio command uses manifest images and preserved flash settings."""

import importlib.util
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest.mock import Mock, patch
import unittest


ROOT = Path(__file__).resolve().parents[3]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


INSTALLER = load("gcu_installer", ROOT / "scripts/gcu-unified-installer.py")
PREFLIGHT = load("gcu_preflight", ROOT / "scripts/gcu-release-preflight.py")
RGB = load("gcu_rgb", ROOT / "scripts/gcu-rgb-settings.py")
TURBO = load("gcu_turbo", ROOT / "scripts/gcu-turbo-settings.py")
SEQUENCE = load("gcu_sequence", ROOT / "scripts/gcu-sequence-settings.py")


class InstallerTests(unittest.TestCase):
    def test_optional_reader_rejects_other_usb_port(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.topology = (1, (2,))
        class FakeUSB:
            device = SimpleNamespace(bus=1, port_numbers=(3,))
            def __enter__(self): return self
            def __exit__(self, *_): return False
        helper = SimpleNamespace(read_consistent=Mock(return_value=()))
        with patch.dict(sys.modules, {"calibration": SimpleNamespace(StockUSB=lambda _: FakeUSB())}), \
                patch.object(INSTALLER, "sibling", return_value=helper):
            with self.assertRaisesRegex(ValueError, "different USB device"):
                backend._read_optional_record("rgb-v1")
        helper.read_consistent.assert_not_called()

    def test_declared_optional_records_have_private_verified_source_backup(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.optional_backups = {}
        turbo = bytes((0xB3, 1, 0, 0)) + bytes(16)
        sequence = tuple(bytes((0xB5, 1, 0, 0, profile)) + bytes(36)
                         for profile in range(4))
        backend._read_optional_record = Mock(side_effect=lambda name:
            {"rgb-v1": (RGB, ()), "turbo-v1": (TURBO, turbo),
             "sequence-v1": (SEQUENCE, sequence)}[name])
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            source = {"rp2040": 1798120022, "esp32": 0xB005}
            names = ["rgb-v1", "turbo-v1", "sequence-v1"]
            backend.save_optional_records(folder, source, names)
            self.assertEqual(RGB.verify_backup((folder / "rgb.gcrb").read_bytes()),
                             (source["rp2040"], source["esp32"], ()))
            self.assertEqual(TURBO.verify_backup((folder / "turbo.gctb").read_bytes()),
                             (source["rp2040"], source["esp32"], turbo))
            self.assertEqual(SEQUENCE.verify_backup((folder / "sequence.gcsq").read_bytes()),
                             (source["rp2040"], source["esp32"], sequence))
            backend.require_optional_records_unchanged(names)
            backend._read_optional_record = Mock(return_value=(TURBO,
                turbo[:12] + bytes((2, 50, 100, 0)) + turbo[16:]))
            with self.assertRaisesRegex(ValueError, "changed"):
                backend.require_optional_records_unchanged(["turbo-v1"])

    def test_local_pair_commands_use_three_verified_target_images(self):
        package = ROOT / "GCU-R4K-Local"
        manifest = json.loads((package / "GCU-R4K-Enhancement/compatibility.json").read_text())
        PREFLIGHT.verify_manifest(package, manifest)
        recovery = load("gcu_recover", package / "GCU-R4K-Recovery/tools/recover.py")
        base = recovery.radio_command(package / "GCU-R4K-Recovery", "usb", "bridge")
        for pair in manifest["pairs"]:
            with self.subTest(pair=pair["name"]):
                command = INSTALLER.radio_write_command(base, pair["esp32"]["segments"],
                                                        package, PREFLIGHT)
                self.assertEqual(command[:base.index("write_flash") + 1],
                                 base[:base.index("write_flash") + 1])
                self.assertIn("--flash_mode", command)
                self.assertEqual(command[command.index("--flash_mode") + 1], "keep")
                self.assertNotIn("erase_flash", command)
                self.assertNotIn("write_flash_status", command)
                self.assertEqual(command[-6::2], ["0x1000", "0x8000", "0x10000"])
                self.assertEqual([Path(value).name for value in command[-5::2]],
                                 [Path(part["image"]["path"]).name
                                  for part in pair["esp32"]["segments"]])


if __name__ == "__main__":
    unittest.main()
