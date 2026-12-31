"""Resume the production installer path against a synthetic HOJA update device."""

import importlib.util
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch


ROOT = Path(__file__).resolve().parents[3]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


INSTALLER = load("gcu_resume_installer", ROOT / "scripts/gcu-unified-installer.py")
RECEIPT = load("gcu_resume_receipt", ROOT / "scripts/gcu-pair-resume-receipt.py")
FLASH_MODEL = load("gcu_resume_flash_model", ROOT / "tests/gcu-qualification/closed-shell-update.py")


class ResumeFlowTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.private = self.root / "private"
        self.private.mkdir(mode=0o700)
        self.boot, self.top, self.app = (b"B" * 0x8000, b"P" * 0x10000,
                                         b"W" * (4 * FLASH_MODEL.installer.SECTOR))
        top_file = self.private / RECEIPT.TOP_NAME
        top_file.write_bytes(self.top)
        top_file.chmod(0o600)
        self.manifest_file = self.root / "compatibility.json"
        self.manifest_file.write_text('{"hardware":"GCU-R4K"}')
        self.topology = (1, (2,))
        RECEIPT.create(self.private, "source", "target", self.topology,
                       self.manifest_file.read_bytes(), self.app, self.boot, self.top)
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.root = self.root
        backend.output = self.private
        backend.package = self.root / "owner-package"
        backend.manifest_file = self.manifest_file
        backend.source_name = "source"
        backend.target_name = "target"
        backend.topology = None
        backend.optional_backups = {}
        backend.manifest = {"pairs": [
            {"name": "source", "rp2040": {"version": 10},
             "esp32": {"version": "0xB005"}},
            {"name": "target", "rp2040": {"version": 11},
             "esp32": {"version": "0xB005"}}]}
        backend.snapshot = SimpleNamespace(
            private_destination_allowed=Mock(return_value=True),
            checkout_root_for=Mock(return_value=None),
            verify_private_snapshot=Mock(return_value={"rp2040": 10, "esp32": 0xB005}))
        backend.preflight = SimpleNamespace(CONFIG_SIZES=(1,) * 9,
            verified_closed_case_application=Mock(return_value=self.app))
        backend._require_no_unqualified_host_record = Mock()
        backend._require_target_record_capacity = Mock()
        backend.load_optional_backups = Mock()
        backend.require_configuration_unchanged = Mock()
        backend._wait_pair = Mock(return_value={"blocks": ()})
        self.backend = backend
        self.plan = {"radio_write_required": False, "rp2040_write_required": True,
                     "source_optional_records": [], "target_optional_records": []}
        self.link = SimpleNamespace(
            read=Mock(side_effect=lambda offset, length: self.boot if offset == 0 else self.top),
            write_app=Mock(), reboot=Mock(), close=Mock())
        self.updater = SimpleNamespace(BOOT_SIZE=0x8000, TOP_OFFSET=0xF0000,
            FLASH_SIZE=0x100000, wait_device=Mock(return_value="update-device"),
            HojaLink=Mock(return_value=self.link))
        self.modules = {"ch340": SimpleNamespace(protocol_ch340=SimpleNamespace(
                           usb_backend=lambda: "backend")),
                        "ch340.protocol_ch340": SimpleNamespace(usb_backend=lambda: "backend")}

    def run_flow(self, answer="RESUME RP2040 target"):
        with patch.dict(sys.modules, self.modules), \
             patch.object(INSTALLER, "sibling", side_effect=lambda name, _:
                 RECEIPT if name == "gcu-pair-resume-receipt.py" else self.updater), \
             patch("builtins.input", return_value=answer):
            self.backend.resume_rp2040(self.plan)

    def test_complete_resume_verifies_target_and_private_config(self):
        self.run_flow()
        self.updater.wait_device.assert_called_once_with("backend", self.topology)
        self.link.write_app.assert_called_once_with(self.app)
        self.link.reboot.assert_called_once()
        self.link.close.assert_called_once()
        self.backend._wait_pair.assert_called_once_with("target")
        self.backend.require_configuration_unchanged.assert_called_once_with(
            self.private, {"blocks": ()})

    def test_cancel_and_changed_manifest_never_write(self):
        with self.assertRaisesRegex(ValueError, "Owner canceled"):
            self.run_flow(answer="no")
        self.link.write_app.assert_not_called()
        self.link.reboot.assert_not_called()
        self.link.close.assert_called_once()
        self.link.close.reset_mock()
        self.manifest_file.write_text('{"hardware":"different"}')
        with self.assertRaisesRegex(ValueError, "another package"):
            self.run_flow()
        self.updater.wait_device.assert_called_once()  # Only the canceled attempt reached USB.
        self.link.write_app.assert_not_called()

    def test_protected_flash_mismatch_never_requests_consent(self):
        self.link.read.side_effect = lambda offset, length: (
            b"C" * 0x8000 if offset == 0 else self.top)
        with self.assertRaises(ValueError):
            self.run_flow()
        self.link.write_app.assert_not_called()
        self.link.reboot.assert_not_called()
        self.link.close.assert_called_once()

    def test_wrong_usb_port_or_private_snapshot_stops_before_updater_write(self):
        self.updater.wait_device.side_effect = lambda _backend, topology: (
            "update-device" if topology == self.topology else
            (_ for _ in ()).throw(ValueError("wrong Mac USB port")))
        receipt = self.private / RECEIPT.NAME
        data = receipt.read_text().replace('"usb_ports": [2]', '"usb_ports": [3]')
        receipt.write_text(data)
        with self.assertRaisesRegex(ValueError, "wrong Mac USB port"):
            self.run_flow()
        self.updater.HojaLink.assert_not_called()
        self.link.write_app.assert_not_called()
        self.backend.snapshot.verify_private_snapshot.side_effect = ValueError("missing backup")
        with self.assertRaisesRegex(ValueError, "missing backup"):
            self.run_flow()
        self.updater.HojaLink.assert_not_called()

    def test_protected_flash_change_after_consent_stops_prewrite(self):
        original = self.link.read.side_effect
        reads = 0
        def read(offset, length):
            nonlocal reads
            reads += 1
            if reads > 4 and offset == 0:
                return b"C" * 0x8000
            return original(offset, length)
        self.link.read.side_effect = read
        with self.assertRaisesRegex(ValueError, "changed after resume consent"):
            self.run_flow()
        self.link.write_app.assert_not_called()
        self.link.reboot.assert_not_called()

    def test_partial_write_leaves_updater_and_preserves_receipt(self):
        self.link.write_app.side_effect = OSError("synthetic transfer loss")
        with self.assertRaisesRegex(OSError, "synthetic transfer loss"):
            self.run_flow()
        self.link.reboot.assert_not_called()
        self.link.close.assert_called_once()
        self.assertTrue((self.private / RECEIPT.NAME).is_file())
        self.link.write_app.side_effect = None
        self.link.close.reset_mock()
        self.run_flow()  # Fresh consent and exact identity checks permit one reviewed retry.
        self.link.reboot.assert_called_once()
        self.link.close.assert_called_once()

    def test_usb_disconnect_cleanup_does_not_hide_write_failure(self):
        self.link.write_app.side_effect = OSError("transfer disconnected")
        self.link.close.side_effect = OSError("USB already gone")
        with self.assertRaisesRegex(OSError, "transfer disconnected"):
            self.run_flow()
        self.link.reboot.assert_not_called()

    def test_production_hoja_codec_resumes_each_interrupted_sector(self):
        for cut_after in range(4):
            with self.subTest(cut_after=cut_after):
                device = FLASH_MODEL.FlashDevice(fail_after=cut_after)
                first_link = FLASH_MODEL.link_for(device)
                first_link.close = Mock()
                self.link = first_link
                self.updater.HojaLink.return_value = first_link
                with self.assertRaisesRegex(OSError, "injected power loss"):
                    self.run_flow()
                self.assertFalse(device.rebooted)
                self.assertEqual(device.flash[:0x8000], self.boot)
                self.assertEqual(device.flash[0xF0000:], self.top)
                device.fail_after = None
                second_link = FLASH_MODEL.link_for(device)
                second_link.close = Mock()
                self.updater.HojaLink.return_value = second_link
                self.run_flow()
                self.assertTrue(device.rebooted)
                self.assertEqual(device.flash[0x8000:0x8000 + len(self.app)], self.app)
                self.assertEqual(device.flash[:0x8000], self.boot)
                self.assertEqual(device.flash[0xF0000:], self.top)

    def test_radio_change_and_host_store_rejected_before_usb(self):
        for plan in ({**self.plan, "radio_write_required": True},
                     {**self.plan, "source_optional_records": ["hosts-v1"]}):
            with self.assertRaisesRegex(ValueError, "not qualified"):
                self.backend.resume_rp2040(plan)
        self.updater.wait_device.assert_not_called()

    def test_first_host_record_can_resume_only_with_bound_private_top(self):
        self.plan = {**self.plan, "target_optional_records": ["hosts-v1"],
                     "host_introduction_only": True}
        self.run_flow()
        self.link.write_app.assert_called_once_with(self.app)
        self.backend._require_no_unqualified_host_record.assert_called_once_with(self.top)

    def test_post_reboot_identity_failure_does_not_attempt_rollback(self):
        self.backend._wait_pair.side_effect = ValueError("target version mismatch")
        with self.assertRaisesRegex(ValueError, "target version mismatch"):
            self.run_flow()
        self.link.write_app.assert_called_once_with(self.app)
        self.link.reboot.assert_called_once()
        self.backend.require_configuration_unchanged.assert_not_called()


if __name__ == "__main__":
    unittest.main()
