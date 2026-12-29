#!/usr/bin/env python3
"""Exercise the closed-case SRAM watchdog probe without touching USB hardware."""

import hashlib
import importlib.util
from pathlib import Path
import sys
import types
import unittest
from unittest import mock


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "scripts/gcu-ram-watchdog-probe.py"
spec = importlib.util.spec_from_file_location("gcu_ram_watchdog_probe", SOURCE)
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)


class Pad:
    def __init__(self, *args):
        self.device = types.SimpleNamespace(bus=1, port_numbers=[2])
        self.commands = []

    def __enter__(self):
        return self

    def __exit__(self, *args):
        pass

    def write(self, data):
        self.commands.append(data)


class Link:
    def __init__(self, device):
        self.reboots = 0

    def read(self, offset, size):
        return b"boot" if offset == 0 else b"top"

    def reboot(self):
        self.reboots += 1

    def close(self):
        pass


class ProbeTests(unittest.TestCase):
    def setUp(self):
        self.before = (probe.VERSION, probe.RADIO, [b"setting"])
        self.boot_hash = hashlib.sha256(b"boot").hexdigest()
        self.top_hash = hashlib.sha256(b"top").hexdigest()
        self.preflight = types.SimpleNamespace(
            read_device_snapshot=mock.Mock(return_value=self.before),
            safe_path=mock.Mock(return_value=ROOT / "GCU-R4K-Local/GCU-R4K-Recovery"))
        self.device = types.SimpleNamespace(bus=1, address=4)
        self.rom = types.SimpleNamespace(
            wait_rom=mock.Mock(return_value=self.device),
            rom_at=mock.Mock(return_value=None),
            rom_selector=mock.Mock(return_value=["--address", "4"]))
        self.link = Link(None)
        self.closed = types.SimpleNamespace(
            wait_device=mock.Mock(return_value=self.device),
            HojaLink=mock.Mock(return_value=self.link))
        self.capture = types.SimpleNamespace(read_after_reboot=mock.Mock(return_value=self.before))
        self.checked = (ROOT, {"recovery": {"directory": "GCU-R4K-Recovery"}},
                        self.preflight, self.rom, self.closed, (1, (2,)),
                        Path("/checked/picotool"), Path("/checked/sram.uf2"),
                        self.top_hash, (b"setting",))
        self.runs = []
        self.reads = [self.boot_hash, self.top_hash]
        self.pad = Pad()
        calibration = types.ModuleType("calibration")
        calibration.COMMAND = 0x42
        calibration.StockUSB = lambda *args: self.pad
        ch340 = types.ModuleType("ch340")
        protocol = types.ModuleType("ch340.protocol_ch340")
        protocol.usb_backend = lambda: "fake-backend"
        usb = types.ModuleType("usb")
        core = types.ModuleType("usb.core")
        core.USBError = type("USBError", (Exception,), {})
        core.find = lambda **kwargs: []
        usb.core = core
        ch340.protocol_ch340 = protocol
        self.modules = mock.patch.dict(sys.modules, {
            "calibration": calibration, "ch340": ch340,
            "ch340.protocol_ch340": protocol, "usb": usb, "usb.core": core})
        self.modules.start()
        self.addCleanup(self.modules.stop)
        self.patches = [
            mock.patch.object(probe, "BOOT_SHA256", self.boot_hash),
            mock.patch.object(probe, "load", return_value=self.capture),
            mock.patch.object(probe, "rom_read", side_effect=lambda *args: self.reads.pop(0)),
            mock.patch.object(probe.subprocess, "run", side_effect=self.record_run),
        ]
        for patch in self.patches:
            patch.start()
            self.addCleanup(patch.stop)

    def record_run(self, command, **kwargs):
        self.runs.append(command)
        return types.SimpleNamespace(returncode=0)

    def test_success_starts_ram_image_and_returns_to_normal_application(self):
        self.assertEqual(probe.probe(self.checked), "updater-after-watchdog-expiry")
        self.assertEqual(self.pad.commands, [bytes((0x42, 0, 10))])
        self.assertEqual([command[1] for command in self.runs], ["load"])
        self.assertEqual(self.runs[0][2:4], ["-v", "-x"])
        self.assertEqual(self.link.reboots, 1)
        self.capture.read_after_reboot.assert_called_once()

    def test_changed_private_flash_stops_before_loading_and_returns_from_rom(self):
        self.reads[1] = hashlib.sha256(b"changed").hexdigest()
        self.rom.rom_at.return_value = self.device
        with self.assertRaisesRegex(ValueError, "private capture"):
            probe.probe(self.checked)
        self.assertEqual([command[1] for command in self.runs], ["reboot"])
        self.capture.read_after_reboot.assert_called_once()

    def test_changed_settings_stop_before_rom_entry(self):
        self.before = (probe.VERSION, probe.RADIO, [b"different"])
        self.preflight.read_device_snapshot.return_value = self.before
        with self.assertRaisesRegex(ValueError, "private capture"):
            probe.probe(self.checked)
        self.assertEqual(self.pad.commands, [])
        self.assertEqual(self.runs, [])

    def test_updater_reboot_error_attempts_same_port_return(self):
        usb_error = sys.modules["usb.core"].USBError
        self.link.reboot = mock.Mock(side_effect=[usb_error("detached"), None])
        self.closed.update_device = mock.Mock(return_value=self.device)
        with self.assertRaises(usb_error):
            probe.probe(self.checked)
        self.assertEqual(self.link.reboot.call_count, 2)
        self.closed.update_device.assert_called_once_with("fake-backend", (1, (2,)))
        self.capture.read_after_reboot.assert_called_once()


if __name__ == "__main__":
    unittest.main()
