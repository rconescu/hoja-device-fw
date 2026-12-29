"""Check the isolated closed-case ESP32 plan and CH340 modem encoding."""

import importlib.util
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / 'scripts' / file)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


auto = load('gcu_ch340_auto', 'gcu-ch340-auto.py')
radio = load('gcu_closed_shell_radio', 'gcu-closed-shell-radio.py')


class ClosedCaseRadioTests(unittest.TestCase):
    def test_external_button_entry_cannot_start_radio_write(self):
        with patch.object(sys, 'argv', ['radio.py', 'install', '--boot-chord',
                                        '--root', '/missing']), \
             patch.object(radio, 'load') as load:
            with self.assertRaisesRegex(ValueError, 'read-only'):
                radio.main()
        load.assert_not_called()

    def test_installed_wake_repair_selects_its_verified_private_snapshot(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            backup = root / 'Private Before 1798360006'
            backup.mkdir()
            blocks = tuple(bytes((index,)) for index in range(9))
            for index, block in enumerate(blocks):
                (backup / f'block-{index}.bin').write_bytes(block)
            observed = []

            def verify(path, sizes):
                observed.append((path, sizes))
                return {'rp2040': 1798360005, 'esp32': 0xB005}

            snapshot = SimpleNamespace(verify_private_snapshot=verify)
            self.assertEqual(radio.checked_backup(root, 1798360006, snapshot,
                                                   (1,) * 9), blocks)
            self.assertEqual(observed, [(backup, (1,) * 9)])

            bad = SimpleNamespace(verify_private_snapshot=lambda *_:
                                  {'rp2040': 1798360005, 'esp32': 0xA02C})
            with self.assertRaisesRegex(ValueError, 'firmware pair'):
                radio.checked_backup(root, 1798360006, bad, (1,) * 9)
            with self.assertRaisesRegex(ValueError, 'Unexpected RP2040'):
                radio.checked_backup(root, 1798360007, snapshot, (1,) * 9)

    def test_dtr_rts_are_independent_and_inverted_for_ch340(self):
        self.assertEqual(auto.modem_value(False, False), 0xff)
        self.assertEqual(auto.modem_value(True, False), 0xdf)
        self.assertEqual(auto.modem_value(False, True), 0xbf)
        self.assertEqual(auto.modem_value(True, True), 0x9f)

    def test_serial_modem_updates_use_the_documented_usb_request(self):
        controls = []

        class Base:
            pass

        class Device:
            def ctrl_transfer(self, *args, **kwargs):
                controls.append((args, kwargs))

        serial_type = auto.auto_serial_class(SimpleNamespace(Serial=Base))
        port = serial_type()
        port.device = Device()
        port._dtr_state = True
        port._rts_state = False
        port._update_dtr_state()
        port._rts_state = True
        port._update_rts_state()
        self.assertEqual([args[2] for args, _ in controls], [0xdf, 0x9f])
        self.assertTrue(all(args[:2] == (0x40, 0xA4) and
                            args[3:] == (0, b'') and kwargs == {'timeout': 1000}
                            for args, kwargs in controls))

    def test_only_same_port_onboard_ch340_is_accepted(self):
        device = SimpleNamespace(bus=0, port_numbers=(1, 1))
        ch340 = SimpleNamespace(devices=lambda: [device])
        self.assertIs(radio.ch340_at_port(ch340, (0, (1, 1))), device)
        with self.assertRaisesRegex(ValueError, 'original Mac port'):
            radio.ch340_at_port(ch340, (0, (1, 2)))
        ch340.devices = lambda: [device, device]
        with self.assertRaisesRegex(ValueError, 'only'):
            radio.ch340_at_port(ch340, (0, (1, 1)))

    def test_esptool_uses_auto_reset_and_keeps_radio_running(self):
        command = radio.esptool_command(Path('/python'), Path('/wrapper'),
                                        Path('/kit'), ['flash_id'])
        self.assertEqual(command[0:5], ['/python', '-E', '-s', '-B', '/wrapper'])
        self.assertEqual(command[command.index('--before') + 1], 'default_reset')
        self.assertEqual(command[command.index('--after') + 1], 'no_reset')
        self.assertEqual(command[-1], 'flash_id')

    def test_rom_fingerprint_exposes_only_complete_hashes(self):
        module = SimpleNamespace(ROM_POINTS={'csb_rx_start': 0x4003972C},
                                 fingerprint=lambda _: {'csb_rx_start': 'a' * 64})
        with patch.object(radio, 'load', return_value=module):
            self.assertEqual(radio.code_fingerprints(Path('/kit')),
                             {'csb_rx_start': 'a' * 64})
            module.fingerprint = lambda _: {'csb_rx_start': 'raw controller data'}
            with self.assertRaisesRegex(ValueError, 'invalid'):
                radio.code_fingerprints(Path('/kit'))
            module.fingerprint = lambda _: {}
            with self.assertRaisesRegex(ValueError, 'Incomplete'):
                radio.code_fingerprints(Path('/kit'))


if __name__ == '__main__':
    unittest.main()
