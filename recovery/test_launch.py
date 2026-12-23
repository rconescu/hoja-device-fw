"""Exercise the packaged launcher's decisions without opening a physical port."""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import launch


class GuidedRecoveryTest(unittest.TestCase):
    @patch.object(launch.time, "sleep")
    @patch.object(launch, "StockUSB")
    @patch.object(launch, "check_firmware")
    @patch.object(launch, "read_block", side_effect=[bytes(5), b"\x2c\xa0\0\0\0"])
    def test_original_radio_retries_after_rom(self, read, firmware, usb, sleep):
        launch.original_status()
        self.assertEqual(read.call_count, 2)
        sleep.assert_called_once_with(0.1)

    @patch.object(launch, "StockUSB")
    @patch.object(launch, "check_firmware")
    @patch.object(launch, "read_block", return_value=b"\x05\xb0\0\0\0")
    def test_original_status_rejects_real_version_mismatch_without_retry(self, read, firmware, usb):
        with self.assertRaisesRegex(ValueError, "0xB005"):
            launch.original_status()
        read.assert_called_once()

    @patch("builtins.input", return_value="")
    @patch.object(launch, "original_status")
    @patch.object(launch, "load_verified_backup")
    @patch.object(launch, "copy_uf2")
    @patch.object(launch, "radio_port", return_value="usb")
    @patch.object(launch, "radio")
    @patch.object(launch, "calibration")
    def test_preflight_never_asks_for_flash(self, calibration, radio, port, copy,
                                             calibration_archive, status, user_input):
        launch.preflight()
        radio.assert_called_once_with("usb", "--probe")
        self.assertEqual(status.call_count, 2)
        self.assertEqual(copy.call_args.args[0].name, "gcu-r4k-radio-recovery.uf2")
        calibration.assert_called_once_with(False)
        calibration_archive.assert_called_once()

    def test_install_cancel_stops_before_write(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / "rp2040"
            target.mkdir()
            (target / "gcu_1.uf2").touch()
            (target / "manifest.json").write_text('{"fw_version":1798031577}')
            with (patch.object(launch, "ROOT", root),
                  patch.object(launch, "check_recovery_routes", return_value="usb"),
                  patch("builtins.input", return_value="NO"),
                  patch.object(launch, "radio") as radio,
                  patch.object(launch, "copy_uf2") as copy):
                with self.assertRaisesRegex(ValueError, "Canceled"):
                    launch.install_candidate()
            radio.assert_not_called()
            copy.assert_not_called()

    def test_radio_failure_never_copies_candidate(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / "rp2040"
            target.mkdir()
            (target / "gcu_1.uf2").touch()
            (target / "manifest.json").write_text('{"fw_version":1798031577}')
            with (patch.object(launch, "ROOT", root),
                  patch.object(launch, "check_recovery_routes", return_value="usb"),
                  patch("builtins.input", return_value="YES"),
                  patch.object(launch, "radio", side_effect=OSError("simulated port loss")) as radio,
                  patch.object(launch, "copy_uf2") as copy):
                with self.assertRaisesRegex(OSError, "simulated port loss"):
                    launch.install_candidate()
            radio.assert_called_once_with("usb", "--write", "bridge")
            copy.assert_not_called()

    def test_success_requires_readback_after_radio_and_controller(self):
        order = []
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / "rp2040"
            target.mkdir()
            (target / "gcu_1.uf2").touch()
            (target / "manifest.json").write_text('{"fw_version":1798035900}')
            with (patch.object(launch, "ROOT", root),
                  patch.object(launch, "check_recovery_routes", return_value="usb"),
                  patch("builtins.input", return_value="YES"),
                  patch.object(launch, "radio", side_effect=lambda *args: order.append(("radio", *args))),
                  patch.object(launch, "copy_uf2", side_effect=lambda image, _: order.append(("copy", image.name))),
                  patch.object(launch, "candidate_status", side_effect=lambda version: order.append(("readback", version)))):
                launch.install_candidate()
        self.assertEqual(order, [("radio", "usb", "--write", "bridge"),
                                 ("copy", "gcu_1.uf2"), ("readback", 1798035900)])
