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
    def test_rearm_link_check_rejects_discarded_section(self):
        discarded = " .text.ns1_wake_session_rearm\n  0x00000000 ns1_wake_session_rearm\n"
        loaded = " .text.ns1_wake_session_rearm\n  0x400d904c ns1_wake_session_rearm\n"
        self.assertFalse(LINK.linked_code_symbol(discarded, "ns1_wake_session_rearm"))
        self.assertTrue(LINK.linked_code_symbol(loaded, "ns1_wake_session_rearm"))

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

    def test_pinned_archive_hook_offsets(self):
        LINK.verify_controller_hook_offsets()

    def test_pinned_csb_indication_boundary(self):
        LINK.verify_csb_indication_boundary()

    def test_changed_csb_indication_boundary_is_rejected(self):
        handler = "<lb_csb_rx_ind_handler>:\n"
        handler += "\n".join(f"l16ui a2, a4, {offset}" if offset in (4, 18) else
                             f"l8ui a2, a4, {offset}" if offset in (6, 16) else
                             f"l32i.n a2, a4, {offset}"
                             for offset in (4, 6, 8, 12, 16, 18))
        handler += "\naddi a7, a4, 24\n\n"
        with patch.object(LINK.subprocess, "check_output", return_value=handler):
            with self.assertRaisesRegex(ValueError, "payload offset changed"):
                LINK.verify_csb_indication_boundary()

    def test_changed_archive_hook_is_rejected(self):
        hci = "<config_hci_funcs_reset>:\n  s32i a9, a8, 0x174\n\n"
        lc = "<config_lc_funcs_reset>:\n  s32i a9, a8, 0x2b0\n\n"
        relocations = ("RELOCATION RECORDS FOR [.text.config_hci_funcs_reset]:\n"
                       "00000018 R_XTENSA_32 r_hci_bt_acl_bdaddr_register_hack\n\n"
                       "RELOCATION RECORDS FOR [.text.config_lc_funcs_reset]:\n"
                       "0000000c R_XTENSA_32 r_lc_start_hack\n\n")
        with patch.object(LINK.subprocess, "check_output",
                          side_effect=[hci, lc, relocations]):
            with self.assertRaisesRegex(ValueError, "hook-table evidence changed"):
                LINK.verify_controller_hook_offsets()


if __name__ == "__main__":
    unittest.main()
