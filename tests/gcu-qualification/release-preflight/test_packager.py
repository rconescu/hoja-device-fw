"""Check pinned offline ROM utility copying without a controller."""

import hashlib
import importlib.util
from pathlib import Path
import tempfile
from unittest.mock import patch
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/package-gcu-unified-installer.py"
SPEC = importlib.util.spec_from_file_location("gcu_packager", SOURCE)
PACKAGER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACKAGER)


class PackagerTests(unittest.TestCase):
    def test_copy_requires_exact_pinned_picotool_and_preserves_layout(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "source"
            output = root / "output"
            output.mkdir()
            entries = []
            for index, relative in enumerate(PACKAGER.PICOTOOL_FILES):
                path = source / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                content = bytes([index]) * (32 + index)
                path.write_bytes(content)
                entries.append(f"{hashlib.sha256(content).hexdigest()}  {relative}\n")
            manifest = source / "SHA256SUMS"
            manifest.write_text("".join(entries))
            digest = hashlib.sha256(manifest.read_bytes()).hexdigest()
            with patch.object(PACKAGER, "PICOTOOL_SOURCE", source), \
                    patch.object(PACKAGER, "PICOTOOL_MANIFEST_SHA256", digest):
                PACKAGER.copy_verified_picotool(output)
                self.assertEqual((output / "rom/bin/picotool").read_bytes(),
                                 (source / "bin/picotool").read_bytes())
                (source / "bin/picotool").write_bytes(b"changed")
                with self.assertRaisesRegex(ValueError, "integrity"):
                    PACKAGER.copy_verified_picotool(output)

    def test_launcher_requires_explicit_restore_flag(self):
        self.assertIn("--picotool-sha256", PACKAGER.TOP_RESTORE_LAUNCHER)
        self.assertIn("shasum -a 256 -c SHA256SUMS", PACKAGER.TOP_RESTORE_LAUNCHER)
        self.assertIn("Pinned recovery-kit manifest differs", PACKAGER.TOP_RESTORE_LAUNCHER)
        self.assertNotIn("--execute-private-restore", PACKAGER.TOP_RESTORE_LAUNCHER)


if __name__ == "__main__":
    unittest.main()
