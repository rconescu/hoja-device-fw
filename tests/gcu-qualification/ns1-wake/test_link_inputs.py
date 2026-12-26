"""The non-flashing ESP32 experiment must reject unpinned dependencies."""

import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-ns1-hybrid-link-check.py"
SPEC = importlib.util.spec_from_file_location("ns1_link_inputs", SOURCE)
LINK = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(LINK)


class LinkInputTests(unittest.TestCase):
    def test_pinned_checkout_is_accepted_without_build_or_usb(self):
        LINK.verify_inputs(LINK.ROOT / "library/HOJA-LIB-RP2040")

    def test_dirty_idf_and_library_are_rejected(self):
        original = LINK.git
        for changed in (LINK.IDF, LINK.ROOT / "library/HOJA-LIB-RP2040"):
            with self.subTest(changed=changed):
                def status(repo, *args):
                    if repo == changed and args == ("status", "--porcelain"):
                        return " M modified.c"
                    return original(repo, *args)

                with patch.object(LINK, "git", side_effect=status):
                    with self.assertRaisesRegex(ValueError, "clean"):
                        LINK.verify_inputs(LINK.ROOT / "library/HOJA-LIB-RP2040")

    def test_wrong_idf_revision_is_rejected(self):
        original = LINK.git

        def revision(repo, *args):
            if repo == LINK.IDF and args == ("rev-parse", "HEAD"):
                return "0" * 40
            return original(repo, *args)

        with patch.object(LINK, "git", side_effect=revision):
            with self.assertRaisesRegex(ValueError, "pinned ESP-IDF"):
                LINK.verify_inputs(LINK.ROOT / "library/HOJA-LIB-RP2040")


if __name__ == "__main__":
    unittest.main()
