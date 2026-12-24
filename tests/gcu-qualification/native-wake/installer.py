"""No-device control-flow checks for the packaged native-wake installer."""
from contextlib import redirect_stdout
import importlib.util
import io
from pathlib import Path
import sys
import unittest
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parents[3]
KIT = ROOT / "GCU-R4K-Local/GCU-R4K-Recovery"
sys.path.insert(0, str(KIT / "tools"))
def load_installer(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


native_installer = load_installer("install_native", ROOT / "scripts/install-gcu-native-wake.py")
poweron_package = ROOT / "GCU-R4K-Local/GCU-R4K-Power-On-Wake-RC/tools/install.py"
poweron_installer = load_installer("install_poweron", poweron_package if poweron_package.exists()
                                   else ROOT / "scripts/install-gcu-poweron-wake.py")
fast_package = ROOT / "GCU-R4K-Local/GCU-R4K-Fast-Wake-Experiment/tools/install.py"
fast_installer = load_installer("install_fast", fast_package if fast_package.exists()
                                else ROOT / "scripts/install-gcu-fast-wake.py")
overlap_package = ROOT / "GCU-R4K-Local/GCU-R4K-RGB-Overlap-Experiment/tools/install.py"
overlap_installer = load_installer("install_overlap", overlap_package if overlap_package.exists()
                                   else ROOT / "scripts/install-gcu-rgb-overlap.py")


class InstallFlow(unittest.TestCase):
    installer = native_installer

    def setUp(self):
        self.install = self.installer
        self.topology = (1, (2, 3))
        self.calibration = (b"a", b"b", b"c")
        self.pad = MagicMock()
        self.pad.device.bus, self.pad.device.port_numbers = self.topology
        self.usb = patch.object(self.install, "StockUSB")
        self.stock = self.usb.start()
        self.stock.return_value.__enter__.return_value = self.pad
        self.addCleanup(self.usb.stop)
        self.preflight = patch.object(self.install, "preflight", return_value=(self.topology, self.calibration))
        self.check = self.preflight.start()
        self.addCleanup(self.preflight.stop)

    def test_cancel_has_no_device_action(self):
        with patch("builtins.input", return_value="NO"), patch.object(self.install, "wait_for_rom") as rom, \
             patch.object(self.install, "copy_uf2") as copy:
            with redirect_stdout(io.StringIO()):
                self.install.install()
        self.stock.assert_not_called()
        rom.assert_not_called()
        copy.assert_not_called()

    def test_approved_order_and_readback(self):
        calls = []
        self.pad.write.side_effect = lambda data: calls.append(("bootsel", data))
        with patch("builtins.input", side_effect=["INSTALL", ""]), \
             patch.object(self.install, "wait_for_rom", side_effect=lambda port: calls.append(("rom", port))), \
             patch.object(self.install, "verify_package", side_effect=lambda: calls.append(("verify",))), \
             patch.object(self.install, "copy_uf2", side_effect=lambda *_: calls.append(("copy",))), \
             patch.object(self.install, "candidate_status", side_effect=lambda version: calls.append(("version", version))), \
             patch.object(self.install, "snapshot", return_value=(self.topology, self.calibration)):
            with redirect_stdout(io.StringIO()):
                self.install.install()
        self.assertEqual([c[0] for c in calls], ["bootsel", "rom", "verify", "copy", "version"])
        self.assertEqual(calls[0][1], bytes((self.install.COMMAND, 0, 10)))
        self.assertEqual(calls[-1][1], self.install.NEW_VERSION)

    def test_changed_port_blocks_bootsel(self):
        self.pad.device.port_numbers = (4,)
        with patch("builtins.input", return_value="INSTALL"):
            with self.assertRaisesRegex(ValueError, "changed USB ports"):
                self.install.install()
        self.pad.write.assert_not_called()

    def test_calibration_change_fails_after_readback(self):
        with patch("builtins.input", side_effect=["INSTALL", ""]), \
             patch.object(self.install, "wait_for_rom"), patch.object(self.install, "verify_package"), \
             patch.object(self.install, "copy_uf2"), patch.object(self.install, "candidate_status"), \
             patch.object(self.install, "snapshot", return_value=(self.topology, (b"changed", b"b", b"c"))):
            with self.assertRaisesRegex(ValueError, "changed"):
                with redirect_stdout(io.StringIO()):
                    self.install.install()

    def test_rom_timeout_never_copies_image(self):
        with patch("builtins.input", return_value="INSTALL"), \
             patch.object(self.install, "wait_for_rom", side_effect=TimeoutError("ROM absent")), \
             patch.object(self.install, "copy_uf2") as copy:
            with self.assertRaisesRegex(TimeoutError, "ROM absent"):
                self.install.install()
        copy.assert_not_called()

    def test_failed_copy_reports_recovery(self):
        output = io.StringIO()
        with patch("builtins.input", return_value="INSTALL"), \
             patch.object(self.install, "wait_for_rom"), patch.object(self.install, "verify_package"), \
             patch.object(self.install, "copy_uf2", side_effect=OSError("transfer failed")):
            with self.assertRaisesRegex(OSError, "transfer failed"):
                with redirect_stdout(output):
                    self.install.install()
        self.assertIn("GCU-R4K-Recovery", output.getvalue())


class PowerOnInstallFlow(InstallFlow):
    installer = poweron_installer

    def test_rollback_cancellation_has_no_device_action(self):
        with patch("builtins.input", return_value="NO"), \
             patch.object(self.install, "wait_for_rom") as rom, \
             patch.object(self.install, "copy_uf2") as copy:
            with redirect_stdout(io.StringIO()):
                self.install.install(rollback=True)
        self.check.assert_called_once_with(self.install.NEW_VERSION)
        self.stock.assert_not_called()
        rom.assert_not_called()
        copy.assert_not_called()

    def test_rollback_uses_previous_image_and_checks_version(self):
        calls = []
        with patch("builtins.input", side_effect=["ROLLBACK", ""]), \
             patch.object(self.install, "wait_for_rom", side_effect=lambda port: calls.append(("rom", port))), \
             patch.object(self.install, "verify_package", side_effect=lambda: calls.append(("verify",))), \
             patch.object(self.install, "copy_uf2", side_effect=lambda image, _: calls.append(("copy", image))), \
             patch.object(self.install, "candidate_status", side_effect=lambda version: calls.append(("version", version))), \
             patch.object(self.install, "snapshot", return_value=(self.topology, self.calibration)):
            with redirect_stdout(io.StringIO()):
                self.install.install(rollback=True)
        self.check.assert_called_once_with(self.install.NEW_VERSION)
        self.assertEqual([item[0] for item in calls], ["rom", "verify", "copy", "version"])
        self.assertEqual(calls[2][1], self.install.ROLLBACK_IMAGE)
        self.assertEqual(calls[3][1], self.install.BASE_VERSION)


class FastWakeInstallFlow(PowerOnInstallFlow):
    installer = fast_installer

    def test_rom_mount_recovery_rechecks_same_port_before_copy(self):
        rom = MagicMock()
        rom.bus, rom.port_numbers = self.topology
        with patch.object(self.install, "usb_backend"), \
             patch.object(self.install.usb.core, "find", return_value=[rom]), \
             patch.object(self.install, "check_volume", side_effect=[ValueError("not mounted"), None]) as volume, \
             patch.object(self.install.time, "monotonic", side_effect=[0, 0, 13, 20, 20.1]), \
             patch.object(self.install.time, "sleep"), \
             patch("builtins.input", return_value="") as prompt:
            self.install.wait_for_rom(self.topology)
        prompt.assert_called_once()
        self.assertEqual(volume.call_count, 2)


class RgbOverlapInstallFlow(InstallFlow):
    installer = overlap_installer


if __name__ == "__main__":
    unittest.main()
