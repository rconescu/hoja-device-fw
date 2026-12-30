"""Read-only pair binding for the owner-local integrated installer rehearsal."""

import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest
import zipfile

SOURCE = Path(__file__).resolve().parents[2] / "scripts/package-leviathan-unified-rehearsal.py"
SPEC = importlib.util.spec_from_file_location("leviathan_unified_rehearsal", SOURCE)
PACKAGE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACKAGE)


class UnifiedRehearsalTests(unittest.TestCase):
    def test_physical_candidate_is_recognized_but_remains_recovery_gated(self):
        manifest = {
            "core_version": 1798534809,
            "deployment_status": "RECOVERY_AND_PHYSICAL_ACCEPTANCE_GATED",
            "build_profile": "integrated-physical-candidate",
            "build_options": {
                "POWERON_WAKE": True, "GRIP_SHUTDOWN": True,
                "WAKE_EARLY_RGB": True, "NATIVE_WAKE": False,
                "GRIP_TRACE": False, "GRIP_VISUAL": False,
            },
        }
        self.assertTrue(PACKAGE.candidate_profile_allowed(manifest))
        for key, value in (("core_version", 1798534808),
                           ("deployment_status", "READY"),
                           ("build_profile", "integrated-rehearsal")):
            changed = {**manifest, key: value}
            self.assertFalse(PACKAGE.candidate_profile_allowed(changed))
        for key in ("POWERON_WAKE", "GRIP_SHUTDOWN", "WAKE_EARLY_RGB"):
            changed = {**manifest, "build_options": {**manifest["build_options"], key: False}}
            self.assertFalse(PACKAGE.candidate_profile_allowed(changed))

    def test_rejects_unsafe_or_incomplete_mac_archive_before_extraction(self):
        with tempfile.TemporaryDirectory() as directory:
            archive = Path(directory) / "Leviathan-macOS.app.zip"
            with zipfile.ZipFile(archive, "w") as bundle:
                bundle.writestr("Leviathan.app/../../outside", b"unsafe")
            with self.assertRaisesRegex(ValueError, "unsafe or duplicate path"):
                PACKAGE.checked_app_archive(archive, {"mac_app_version": "1"})
            with zipfile.ZipFile(archive, "w") as bundle:
                bundle.writestr("Leviathan.app/Contents/Info.plist", b"not a bundle")
            with self.assertRaisesRegex(ValueError, "lacks required bundle resources"):
                PACKAGE.checked_app_archive(archive, {"mac_app_version": "1"})
            for alias in ("Leviathan.app/Contents/./Info.plist",
                          "Leviathan.app/Contents//Info.plist",
                          "Leviathan.app/contents/Info.plist"):
                with zipfile.ZipFile(archive, "w") as bundle:
                    bundle.writestr("Leviathan.app/Contents/Info.plist", b"original")
                    bundle.writestr(alias, b"replacement")
                with self.assertRaisesRegex(ValueError, "unsafe or duplicate path"):
                    PACKAGE.checked_app_archive(archive, {"mac_app_version": "1"})

    def test_pair_binding_keeps_baseline_and_declares_private_gate(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            candidate = root / "candidate"
            output = root / "output"
            candidate.mkdir()
            output.mkdir()
            core = b"bootloader".ljust(0x8000, b"\0") + b"application"
            (candidate / "Leviathan-Core-1798534807.bin").write_bytes(core)
            embedded = hashlib.sha256(core[:0x8000]).hexdigest()
            installed = {
                "name": "wake-grip-diagnostic-1798534805-b005",
                "rp2040": {"version": 1798534805,
                           "reviewed_embedded_bootloader_sha256": embedded,
                           "installed_bootloader_sha256": "a" * 64},
                "esp32": {"version": "0xB005", "segments": [
                    {"offset": offset, "image": {"path": f"radio/{offset}.bin",
                                                   "sha256": "b" * 64 if offset == 0x10000 else "c" * 64}}
                    for offset in (0x1000, 0x8000, 0x10000)]},
                "optional_records": [],
            }
            original = {"name": "original", "rp2040": {"version": 1752900969},
                        "esp32": {"version": "0xA02C"}}
            selected = PACKAGE.selected_pairs({"pairs": [original, installed]})
            self.assertEqual(selected[0]["name"], "original")
            self.assertEqual(selected[1]["name"], installed["name"])
            manifest = {"core_version": 1798534807, "files": {
                "Leviathan-Core-1798534807.bin": "d" * 64,
                "Leviathan-Core-1798534807.uf2": "e" * 64,
                "Leviathan-Wireless-0xB005.bin": "b" * 64,
            }}
            target = PACKAGE.candidate_pair(output, candidate, manifest, selected[1])
            self.assertEqual(target["record_id_count"], 11)
            self.assertEqual(target["optional_records"], PACKAGE.REQUIRED_RECORDS)
            self.assertEqual(target["rp2040"]["reviewed_embedded_bootloader_sha256"], embedded)
            self.assertEqual(target["esp32"], installed["esp32"])
            target["esp32"]["segments"][0]["offset"] = 0
            self.assertEqual(installed["esp32"]["segments"][0]["offset"], 0x1000)
            manifest["files"]["Leviathan-Wireless-0xB005.bin"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "radio differs"):
                PACKAGE.candidate_pair(output, candidate, manifest, selected[1])

            version = 1798534808
            (candidate / f"Leviathan-Core-{version}.bin").write_bytes(core)
            manifest["core_version"] = version
            manifest["files"][f"Leviathan-Core-{version}.bin"] = "d" * 64
            manifest["files"][f"Leviathan-Core-{version}.uf2"] = "e" * 64
            manifest["files"]["Leviathan-Wireless-0xB005.bin"] = "b" * 64
            advanced = PACKAGE.candidate_pair(output, candidate, manifest, selected[1])
            self.assertEqual(advanced["rp2040"]["version"], version)
            self.assertEqual(advanced["name"], f"leviathan-rehearsal-{version}-b005")

    def test_rejects_symlink_and_wrong_root(self):
        with tempfile.TemporaryDirectory() as directory:
            previous = PACKAGE.LOCAL
            try:
                PACKAGE.LOCAL = Path(directory) / "local"
                PACKAGE.LOCAL.mkdir()
                target = PACKAGE.LOCAL / "source.bin"
                target.write_bytes(b"source")
                self.assertEqual(PACKAGE.require_local(target), target)
                (PACKAGE.LOCAL / "alias").symlink_to(target)
                with self.assertRaisesRegex(ValueError, "Symlink"):
                    PACKAGE.require_local(PACKAGE.LOCAL / "alias")
                outside = Path(directory) / "outside.bin"
                outside.write_bytes(b"outside")
                with self.assertRaisesRegex(ValueError, "owner-local"):
                    PACKAGE.require_local(outside)
            finally:
                PACKAGE.LOCAL = previous


if __name__ == "__main__":
    unittest.main()
