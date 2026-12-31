"""Software ROM entry and safe exit for the legacy private top restore wrapper.

Set GCU_CLOSED_CASE_PACKAGE to the exact owner-local 1798360005 hotfix package
for its two optional packaged tests. Newer pair packages use a different path.
"""

import hashlib
import importlib.util
import os
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch


ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location(
    "gcu_closed_top_restore", ROOT / "scripts/gcu-closed-case-top-restore.py")
WRAPPER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(WRAPPER)


class FakePad:
    device = SimpleNamespace(bus=1, port_numbers=(2,))

    def __init__(self):
        self.write = Mock()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        return False


class ClosedCaseTopRestoreTests(unittest.TestCase):
    def setUp(self):
        self.root = Path("/owner-local")
        self.snapshot = self.root / "private-capture"
        self.top = b"P" * 0x10000
        self.blocks = tuple(bytes([i]) for i in range(9))
        self.pad = FakePad()
        self.device = SimpleNamespace(bus=1, address=3)
        self.preflight = SimpleNamespace(
            read_device_snapshot=Mock(side_effect=[
                (WRAPPER.VERSION, WRAPPER.RADIO, tuple(b"old" for _ in range(9)))]),
            safe_path=Mock(return_value=self.root / "GCU-R4K-Recovery"))
        self.rom = SimpleNamespace(
            wait_rom=Mock(return_value=self.device),
            rom_at=Mock(return_value=self.device),
            rom_selector=Mock(return_value=["--bus", "1", "--address", "3"]))
        self.restore = SimpleNamespace(restore=Mock(return_value={
            "sectors_restored": 1, "verified_sha256": hashlib.sha256(self.top).hexdigest()}))
        self.capture = SimpleNamespace(read_after_reboot=Mock(return_value=(
            WRAPPER.VERSION, WRAPPER.RADIO, self.blocks)))
        self.identity = SimpleNamespace(read_receipt=Mock(return_value="1020304050607080"))
        self.checked = (self.root, self.root / WRAPPER.PACKAGE, {"recovery": {"directory": "kit"}},
                        self.preflight, object(), self.rom, self.restore,
                        Path("/picotool"), "a" * 64, Path("/libusb"), "b" * 64)
        self.modules = {
            "calibration": SimpleNamespace(COMMAND=9, StockUSB=lambda _: self.pad),
            "ch340": SimpleNamespace(protocol_ch340=SimpleNamespace(usb_backend=lambda: "usb")),
            "ch340.protocol_ch340": SimpleNamespace(usb_backend=lambda: "usb"),
            "usb": SimpleNamespace(core=SimpleNamespace(find=lambda **_: [], USBError=OSError)),
            "usb.core": SimpleNamespace(find=lambda **_: [], USBError=OSError),
        }

    def load_module(self, filename, _):
        return self.identity if filename == "gcu-top-backup-identity.py" else self.capture

    def run_restore(self, module=WRAPPER):
        with patch.object(module, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(module, "load", side_effect=self.load_module), \
             patch.object(module.subprocess, "run") as reboot, \
             patch.dict(sys.modules, self.modules):
            result = module.restore_from_normal(self.root, self.snapshot)
        return result, reboot

    def test_exact_owner_package_executes_synthetic_closed_case_route(self):
        selected = os.environ.get("GCU_CLOSED_CASE_PACKAGE")
        if not selected:
            self.skipTest("Set GCU_CLOSED_CASE_PACKAGE for exact legacy closed-case package qualification")
        package = Path(selected).resolve(strict=True)
        self.assertEqual(package.parent, ROOT / "GCU-R4K-Local")
        self.assertEqual(package.name, "GCU-R4K-Enhancement-Installed-Hotfix-1798360005")
        for line in (package / "SHA256SUMS").read_text(encoding="ascii").splitlines():
            digest, relative = line.split("  ", 1)
            path = package / relative
            self.assertFalse(path.is_symlink())
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), digest)
        path = package / "tools/gcu-closed-case-top-restore.py"
        self.assertTrue(path.is_file())
        spec = importlib.util.spec_from_file_location("gcu_exact_closed_top", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        result, reboot = self.run_restore(module)
        self.assertEqual(result["sectors_restored"], 1)
        reboot.assert_called_once()

    def test_closed_case_entry_restore_return_and_settings_check(self):
        result, reboot = self.run_restore()
        self.assertEqual(result["sectors_restored"], 1)
        self.pad.write.assert_called_once_with(bytes((9, 0, 10)))
        self.rom.wait_rom.assert_called_once_with((1, (2,)), "usb")
        arguments = self.restore.restore.call_args.args[0]
        self.assertEqual(arguments.backup, self.snapshot / "rp2040-top-64k.bin")
        self.assertTrue(arguments.execute_private_restore)
        reboot.assert_called_once()
        self.capture.read_after_reboot.assert_called_once()

    def test_prewrite_failure_returns_to_normal_without_board_buttons(self):
        class Failed(Exception):
            writes_started = False
        self.restore.restore.side_effect = Failed("canceled before sector write")
        self.capture.read_after_reboot.return_value = (
            WRAPPER.VERSION, WRAPPER.RADIO, tuple(b"old" for _ in range(9)))
        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", side_effect=self.load_module), \
             patch.object(WRAPPER.subprocess, "run") as reboot, \
             patch.dict(sys.modules, self.modules):
            with self.assertRaisesRegex(Failed, "canceled"):
                WRAPPER.restore_from_normal(self.root, self.snapshot)
        reboot.assert_called_once()
        self.capture.read_after_reboot.assert_called_once()

    def test_interrupted_sector_leaves_rom_for_reviewed_resume(self):
        class Failed(Exception):
            writes_started = True
        self.restore.restore.side_effect = Failed("synthetic power loss")
        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", side_effect=self.load_module), \
             patch.object(WRAPPER.subprocess, "run") as reboot, \
             patch.dict(sys.modules, self.modules):
            with self.assertRaisesRegex(Failed, "power loss"):
                WRAPPER.restore_from_normal(self.root, self.snapshot)
        reboot.assert_not_called()
        self.capture.read_after_reboot.assert_not_called()

    def test_wrong_normal_usb_port_stops_before_rom_command(self):
        self.pad.device = SimpleNamespace(bus=1, port_numbers=(3,))
        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", side_effect=self.load_module), \
             patch.dict(sys.modules, self.modules):
            with self.assertRaisesRegex(ValueError, "moved"):
                WRAPPER.restore_from_normal(self.root, self.snapshot)
        self.pad.write.assert_not_called()
        self.rom.wait_rom.assert_not_called()

    def test_trial_requires_private_flash_identity_before_rom_entry(self):
        identity = SimpleNamespace(read_receipt=Mock(return_value=None))
        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", return_value=identity):
            with self.assertRaisesRegex(ValueError, "Bind the private capture"):
                WRAPPER.restore_from_normal(self.root, self.snapshot, trial=True)
        self.pad.write.assert_not_called()

    def test_restore_requires_private_flash_identity_before_rom_entry(self):
        self.identity.read_receipt.return_value = None
        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", side_effect=self.load_module):
            with self.assertRaisesRegex(ValueError, "Bind the private capture"):
                WRAPPER.restore_from_normal(self.root, self.snapshot)
        self.pad.write.assert_not_called()

    def test_closed_case_trial_returns_to_normal_and_verifies_settings(self):
        identity = SimpleNamespace(read_receipt=Mock(return_value="1020304050607080"))
        planner = SimpleNamespace(plan_stale_sector_trial=Mock())
        self.restore.stale_trial = Mock(return_value={
            "sector_restored": 0, "verified_sha256": hashlib.sha256(self.top).hexdigest()})
        self.preflight.read_device_snapshot.side_effect = None
        self.preflight.read_device_snapshot.return_value = (
            WRAPPER.VERSION, WRAPPER.RADIO, self.blocks)

        def selected_module(filename, _):
            return {"gcu-top-backup-identity.py": identity,
                    "gcu-private-sector-trial.py": planner}.get(filename, self.capture)

        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", side_effect=selected_module), \
             patch.object(WRAPPER.subprocess, "run") as reboot, \
             patch.dict(sys.modules, self.modules):
            result = WRAPPER.restore_from_normal(self.root, self.snapshot, trial=True)
        self.assertEqual(result["sector_restored"], 0)
        self.pad.write.assert_called_once()
        self.restore.stale_trial.assert_called_once()
        self.assertTrue(self.restore.stale_trial.call_args.args[0].execute_stale_trial)
        reboot.assert_called_once()
        self.capture.read_after_reboot.assert_called_once()

    def test_trial_rejects_changed_settings_before_rom_entry(self):
        identity = SimpleNamespace(read_receipt=Mock(return_value="1020304050607080"))
        planner = SimpleNamespace(plan_stale_sector_trial=Mock())

        def selected_module(filename, _):
            return {"gcu-top-backup-identity.py": identity,
                    "gcu-private-sector-trial.py": planner}.get(filename, self.capture)

        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", side_effect=selected_module):
            with self.assertRaisesRegex(ValueError, "configuration differs"):
                WRAPPER.restore_from_normal(self.root, self.snapshot, trial=True)
        self.pad.write.assert_not_called()

    def test_closed_case_flash_id_binding_returns_to_normal_without_restore(self):
        receipt = self.snapshot / "rp2040-top-64k.bin.identity.json"
        identity = SimpleNamespace(receipt_path=Mock(return_value=receipt),
                                   bind=Mock(return_value=receipt))
        self.preflight.read_device_snapshot.side_effect = None
        self.preflight.read_device_snapshot.return_value = (
            WRAPPER.VERSION, WRAPPER.RADIO, self.blocks)

        def selected_module(filename, _):
            return identity if filename == "gcu-top-backup-identity.py" else self.capture

        with patch.object(WRAPPER, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(WRAPPER, "load", side_effect=selected_module), \
             patch.object(WRAPPER.subprocess, "run") as reboot, \
             patch.dict(sys.modules, self.modules):
            result = WRAPPER.restore_from_normal(self.root, self.snapshot, bind=True)
        self.assertEqual(result, receipt)
        self.pad.write.assert_called_once()
        identity.bind.assert_called_once()
        self.assertTrue(identity.bind.call_args.args[0].execute_ram_id_probe)
        self.restore.restore.assert_not_called()
        reboot.assert_called_once()
        self.capture.read_after_reboot.assert_called_once()

    def test_exact_package_binding_uses_nonwriting_route(self):
        selected = os.environ.get("GCU_CLOSED_CASE_PACKAGE")
        if not selected:
            self.skipTest("Set GCU_CLOSED_CASE_PACKAGE for exact legacy closed-case package qualification")
        package = Path(selected).resolve(strict=True)
        self.assertEqual(package.parent, ROOT / "GCU-R4K-Local")
        self.assertEqual(package.name, "GCU-R4K-Enhancement-Installed-Hotfix-1798360005")
        path = package / "tools/gcu-closed-case-top-restore.py"
        spec = importlib.util.spec_from_file_location("gcu_exact_closed_bind", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        receipt = self.snapshot / "rp2040-top-64k.bin.identity.json"
        identity = SimpleNamespace(receipt_path=Mock(return_value=receipt),
                                   bind=Mock(return_value=receipt))
        self.preflight.read_device_snapshot.side_effect = None
        self.preflight.read_device_snapshot.return_value = (
            WRAPPER.VERSION, WRAPPER.RADIO, self.blocks)

        def selected_module(filename, _):
            return identity if filename == "gcu-top-backup-identity.py" else self.capture

        with patch.object(module, "prepare", return_value=(
                self.checked, (self.top, (1, (2,)), self.blocks))), \
             patch.object(module, "load", side_effect=selected_module), \
             patch.object(module.subprocess, "run") as reboot, \
             patch.dict(sys.modules, self.modules):
            result = module.restore_from_normal(self.root, self.snapshot, bind=True)
        self.assertEqual(result, receipt)
        identity.bind.assert_called_once()
        self.restore.restore.assert_not_called()
        reboot.assert_called_once()


if __name__ == "__main__":
    unittest.main()
