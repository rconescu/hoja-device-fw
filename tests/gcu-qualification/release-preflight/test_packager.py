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
    def test_closed_case_image_validator_is_packaged_with_preflight(self):
        self.assertIn("gcu-uf2-app.py", PACKAGER.SOURCES)
        self.assertIn("gcu-pair-resume-receipt.py", PACKAGER.SOURCES)
        for name in ("gcu-closed-shell-install.py", "gcu-closed-shell-radio.py",
                     "gcu-ns1-rom-fingerprint.py",
                     "gcu-ch340-auto.py", "gcu-closed-case-rom-top.py"):
            self.assertIn(name, PACKAGER.SOURCES)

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

    def test_private_identity_binder_is_packaged_without_implicit_probe(self):
        self.assertIn("gcu-top-backup-identity.py", PACKAGER.SOURCES)
        self.assertIn("gcu-top-backup-identity.py", PACKAGER.TOP_BIND_LAUNCHER)
        self.assertIn("shasum -a 256 -c SHA256SUMS", PACKAGER.TOP_BIND_LAUNCHER)
        self.assertNotIn("--execute-ram-id-probe", PACKAGER.TOP_BIND_LAUNCHER)

    def test_private_comparison_launcher_requires_two_dumps_and_has_no_usb_path(self):
        launcher = PACKAGER.PRIVATE_COMPARE_LAUNCHER
        self.assertIn('if (( $# != 2 )); then', launcher)
        self.assertIn('shasum -a 256 -c SHA256SUMS', launcher)
        self.assertIn('gcu-host-record-inspect.py" "$1" "$2"', launcher)
        self.assertNotIn('--execute', launcher)

    def test_guided_update_launcher_checks_both_offline_packages(self):
        self.assertIn("shasum -a 256 -c SHA256SUMS", PACKAGER.GUIDED_UPDATE_LAUNCHER)
        self.assertIn('shasum -a 256 -c SHA256SUMS >/dev/null',
                      PACKAGER.GUIDED_UPDATE_LAUNCHER)
        self.assertIn("gcu-owner-update.py", PACKAGER.GUIDED_UPDATE_LAUNCHER)
        self.assertNotIn("--execute", PACKAGER.GUIDED_UPDATE_LAUNCHER)
        self.assertIn("gcu-owner-update.py", PACKAGER.SOURCES)

    def test_closed_case_launcher_requires_checked_packages_and_explicit_action(self):
        launcher = PACKAGER.CLOSED_CASE_LAUNCHER
        self.assertIn('shasum -a 256 -c SHA256SUMS >/dev/null', launcher)
        self.assertIn('gcu-closed-shell-install.py', launcher)
        self.assertIn('set -- probe', launcher)
        self.assertIn('"$@" --root "$root"', launcher)
        self.assertNotIn(' install ', launcher)
        radio = PACKAGER.CLOSED_CASE_RADIO_LAUNCHER
        self.assertIn('set -- plan', radio)
        self.assertIn('gcu-closed-shell-radio.py', radio)
        self.assertNotIn(' install ', radio)

    def test_private_capture_is_packaged_as_nonwriting_default(self):
        launcher = PACKAGER.PRIVATE_CAPTURE_LAUNCHER
        self.assertTrue((ROOT / "scripts/gcu-closed-case-snapshot.py").is_file())
        self.assertIn('shasum -a 256 -c SHA256SUMS >/dev/null', launcher)
        self.assertIn('gcu-closed-case-snapshot.py" --root "$root" "$@"', launcher)
        self.assertNotIn('--capture', launcher)

    def test_closed_case_rom_top_requires_explicit_probe(self):
        launcher = PACKAGER.ROM_TOP_LAUNCHER
        self.assertTrue((ROOT / "scripts/gcu-closed-case-rom-top.py").is_file())
        self.assertIn('shasum -a 256 -c SHA256SUMS >/dev/null', launcher)
        self.assertIn('gcu-closed-case-rom-top.py" --root "$root" "$@"', launcher)
        self.assertNotIn('--probe', launcher)

    def test_private_closed_case_restore_defaults_to_nonwriting_plan(self):
        launcher = PACKAGER.PRIVATE_CLOSED_RESTORE_LAUNCHER
        self.assertTrue((ROOT / "scripts/gcu-closed-case-top-restore.py").is_file())
        self.assertIn('shasum -a 256 -c SHA256SUMS >/dev/null', launcher)
        self.assertIn('gcu-closed-case-top-restore.py" --root "$root" "$@"', launcher)
        self.assertNotIn('--restore', launcher)
        self.assertNotIn('--trial', launcher)
        self.assertNotIn('--bind', launcher)
        self.assertIn("gcu-private-sector-trial.py", PACKAGER.SOURCES)

    def test_recovery_plan_launcher_has_no_execute_path(self):
        self.assertIn("gcu-release-plan.py", PACKAGER.RECOVERY_PLAN_LAUNCHER)
        self.assertIn("shasum -a 256 -c SHA256SUMS", PACKAGER.RECOVERY_PLAN_LAUNCHER)
        self.assertNotIn("--execute", PACKAGER.RECOVERY_PLAN_LAUNCHER)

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
