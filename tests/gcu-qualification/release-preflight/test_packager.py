import hashlib
import importlib.util
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location(
    "gcu_installer_packager", ROOT / "scripts/package-gcu-unified-installer.py")
PACKAGER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACKAGER)


class PackagerTests(unittest.TestCase):
    def test_rom_utility_copy_is_idempotent_and_repairs_read_only_file(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "pinned"
            output = Path(directory) / "package"
            source.mkdir()
            output.mkdir()
            entries = []
            for name in PACKAGER.PICOTOOL_FILES:
                file = source / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_bytes((name + " verified test data").encode())
                entries.append(f"{hashlib.sha256(file.read_bytes()).hexdigest()}  {name}\n")
            manifest = "".join(entries).encode()
            (source / "SHA256SUMS").write_bytes(manifest)
            with patch.object(PACKAGER, "PICOTOOL_SOURCE", source), \
                 patch.object(PACKAGER, "PICOTOOL_MANIFEST_SHA256",
                              hashlib.sha256(manifest).hexdigest()):
                PACKAGER.copy_verified_picotool(output)
                destination = output / "rom/lib/libusb-1.0.0.dylib"
                expected = destination.read_bytes()
                os.chmod(destination, 0o444)
                PACKAGER.copy_verified_picotool(output)
                self.assertEqual(destination.read_bytes(), expected)
                os.chmod(destination, 0o644)
                destination.write_bytes(b"damaged")
                os.chmod(destination, 0o444)
                PACKAGER.copy_verified_picotool(output)
                self.assertEqual(destination.read_bytes(), expected)
                self.assertEqual(list((output / "rom/lib").glob(".gcu-rom-*")), [])
                (source / "bin/picotool").write_bytes(b"damaged source")
                with self.assertRaisesRegex(ValueError, "integrity"):
                    PACKAGER.copy_verified_picotool(output)
                self.assertEqual(destination.read_bytes(), expected)


if __name__ == "__main__":
    unittest.main()
