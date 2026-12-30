"""The offline package must identify the built feature set and reject mixups."""

import importlib.util
from pathlib import Path
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[2] / "scripts/package-leviathan-candidate.py"
SPEC = importlib.util.spec_from_file_location("leviathan_package", SOURCE)
PACKAGE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACKAGE)


class BuildProfileTests(unittest.TestCase):
    def test_build_revision_allows_only_packaging_side_changes(self):
        self.assertTrue(PACKAGE.packaging_only_changes([
            "docs/qualification/release.md", "tests/gcu-qualification/package.py",
            "apps/HojaConfig/Tests/HojaConfigCoreTests/Identity.swift",
            "scripts/package-leviathan-candidate.py",
        ]))
        for path in ("rp2040/gcu_1/main.c", "library/HOJA-LIB-RP2040",
                     "apps/HojaConfig/Sources/HojaConfigApple/App.swift", "scripts/build-gcu-v1.sh"):
            self.assertFalse(PACKAGE.packaging_only_changes([path]))

    def test_integrated_profile_requires_every_feature_and_disabled_experiments(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            cache = root / "ninja/CMakeCache.txt"
            binary = root / "source/builds/gcu_1/gcu_1.bin"
            cache.parent.mkdir()
            binary.parent.mkdir(parents=True)
            binary.write_bytes(b"fixture")

            def write_cache(off=()):
                names = PACKAGE.INTEGRATED_FEATURES | PACKAGE.DISABLED_EXPERIMENTS
                cache.write_text("".join(
                    f"HOJA_{'NS2_USB_ENROLL' if name == 'NS2_USB_ENROLL' else 'GCU_R4K_' + name}:BOOL="
                    f"{'OFF' if name in off else 'ON'}\n" for name in sorted(names)) +
                    "HOJA_GCU_R4K_WAKE_WINDOW_MS:STRING=9000\n"
                    "HOJA_NS2_USB_PAIRING:STRING=1\n")

            write_cache(PACKAGE.DISABLED_EXPERIMENTS)
            flags = PACKAGE.feature_flags(cache, binary, "integrated-rehearsal")
            self.assertTrue(flags["OUTPUT_RGB"])
            self.assertFalse(flags["GRIP_SHUTDOWN"])
            self.assertEqual(PACKAGE.integration_settings(cache, "integrated-rehearsal"),
                             (9000, True))
            cache.write_text(cache.read_text().replace("STRING=9000", "STRING=5000"))
            with self.assertRaisesRegex(ValueError, "reviewed integrated"):
                PACKAGE.integration_settings(cache, "integrated-rehearsal")
            write_cache(PACKAGE.DISABLED_EXPERIMENTS)
            with self.assertRaisesRegex(ValueError, "Baseline profile"):
                PACKAGE.feature_flags(cache, binary, "baseline")
            write_cache(PACKAGE.DISABLED_EXPERIMENTS | {"OUTPUT_RGB"})
            with self.assertRaisesRegex(ValueError, "reviewed integrated"):
                PACKAGE.feature_flags(cache, binary, "integrated-rehearsal")
            write_cache(PACKAGE.DISABLED_EXPERIMENTS)
            with self.assertRaisesRegex(ValueError, "does not belong"):
                PACKAGE.feature_flags(cache, root / "other.bin", "integrated-rehearsal")


if __name__ == "__main__":
    unittest.main()
