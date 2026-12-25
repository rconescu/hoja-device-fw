"""The exact local radio command uses manifest images and preserved flash settings."""

import importlib.util
import json
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[3]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


INSTALLER = load("gcu_installer", ROOT / "scripts/gcu-unified-installer.py")
PREFLIGHT = load("gcu_preflight", ROOT / "scripts/gcu-release-preflight.py")


class InstallerTests(unittest.TestCase):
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
