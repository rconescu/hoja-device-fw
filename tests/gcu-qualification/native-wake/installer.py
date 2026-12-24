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
spec = importlib.util.spec_from_file_location("install_native", ROOT / "scripts/install-gcu-native-wake.py")
install = importlib.util.module_from_spec(spec)
spec.loader.exec_module(install)


class InstallFlow(unittest.TestCase):
    def setUp(self):
        self.topology = (1, (2, 3))
        self.calibration = (b"a", b"b", b"c")
        self.pad = MagicMock()
        self.pad.device.bus, self.pad.device.port_numbers = self.topology
        self.usb = patch.object(install, "StockUSB")
        self.stock = self.usb.start()
        self.stock.return_value.__enter__.return_value = self.pad
        self.addCleanup(self.usb.stop)
        self.preflight = patch.object(install, "preflight", return_value=(self.topology, self.calibration))
        self.check = self.preflight.start()
        self.addCleanup(self.preflight.stop)

    def test_cancel_has_no_device_action(self):
        with patch("builtins.input", return_value="NO"), patch.object(install, "wait_for_rom") as rom, \
             patch.object(install, "copy_uf2") as copy:
            with redirect_stdout(io.StringIO()):
                install.install()
        self.stock.assert_not_called()
        rom.assert_not_called()
        copy.assert_not_called()

    def test_approved_order_and_readback(self):
        calls = []
        self.pad.write.side_effect = lambda data: calls.append(("bootsel", data))
        with patch("builtins.input", side_effect=["INSTALL", ""]), \
             patch.object(install, "wait_for_rom", side_effect=lambda port: calls.append(("rom", port))), \
             patch.object(install, "verify_package", side_effect=lambda: calls.append(("verify",))), \
             patch.object(install, "copy_uf2", side_effect=lambda *_: calls.append(("copy",))), \
             patch.object(install, "candidate_status", side_effect=lambda version: calls.append(("version", version))), \
             patch.object(install, "snapshot", return_value=(self.topology, self.calibration)):
            with redirect_stdout(io.StringIO()):
                install.install()
        self.assertEqual([c[0] for c in calls], ["bootsel", "rom", "verify", "copy", "version"])
        self.assertEqual(calls[0][1], bytes((install.COMMAND, 0, 10)))
        self.assertEqual(calls[-1][1], install.NEW_VERSION)

    def test_changed_port_blocks_bootsel(self):
        self.pad.device.port_numbers = (4,)
        with patch("builtins.input", return_value="INSTALL"):
            with self.assertRaisesRegex(ValueError, "changed USB ports"):
                install.install()
        self.pad.write.assert_not_called()

    def test_calibration_change_fails_after_readback(self):
        with patch("builtins.input", side_effect=["INSTALL", ""]), \
             patch.object(install, "wait_for_rom"), patch.object(install, "verify_package"), \
             patch.object(install, "copy_uf2"), patch.object(install, "candidate_status"), \
             patch.object(install, "snapshot", return_value=(self.topology, (b"changed", b"b", b"c"))):
            with self.assertRaisesRegex(ValueError, "Calibration changed"):
                with redirect_stdout(io.StringIO()):
                    install.install()

    def test_rom_timeout_never_copies_image(self):
        with patch("builtins.input", return_value="INSTALL"), \
             patch.object(install, "wait_for_rom", side_effect=TimeoutError("ROM absent")), \
             patch.object(install, "copy_uf2") as copy:
            with self.assertRaisesRegex(TimeoutError, "ROM absent"):
                install.install()
        copy.assert_not_called()

    def test_failed_copy_reports_recovery(self):
        output = io.StringIO()
        with patch("builtins.input", return_value="INSTALL"), \
             patch.object(install, "wait_for_rom"), patch.object(install, "verify_package"), \
             patch.object(install, "copy_uf2", side_effect=OSError("transfer failed")):
            with self.assertRaisesRegex(OSError, "transfer failed"):
                with redirect_stdout(output):
                    install.install()
        self.assertIn("GCU-R4K-Recovery", output.getvalue())


if __name__ == "__main__":
    unittest.main()
