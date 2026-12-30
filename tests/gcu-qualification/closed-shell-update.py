"""Exercise the production closed-case update commands with modeled flash faults."""

import importlib.util
from pathlib import Path
import hashlib
import struct
import subprocess
import sys
import tempfile
import unittest


path = Path(__file__).resolve().parents[2] / "scripts/gcu-closed-shell-install.py"
spec = importlib.util.spec_from_file_location("gcu_closed_shell", path)
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


class FlashDevice:
    def __init__(self, fail_after=None):
        self.flash = bytearray(b'\xff' * installer.FLASH_SIZE)
        self.flash[:installer.BOOT_SIZE] = b'B' * installer.BOOT_SIZE
        self.flash[installer.TOP_OFFSET:] = b'P' * (installer.FLASH_SIZE - installer.TOP_OFFSET)
        self.flash[installer.APP_OFFSET:installer.APP_OFFSET + installer.SECTOR] = b'A' * installer.SECTOR
        self.first = bytearray(self.flash[installer.APP_OFFSET:installer.APP_OFFSET + installer.SECTOR])
        self.pending = None
        self.inbox = bytearray()
        self.ack = False
        self.written = []
        self.fail_after = fail_after
        self.rebooted = False

    def write(self, endpoint, data, timeout):
        assert endpoint == 0x01 and timeout == 5000
        data = bytes(data)
        if self.pending:
            address, length = self.pending
            assert len(data) == length
            offset = address - installer.FLASH_BASE
            if offset == installer.APP_OFFSET:
                self.first[:] = data
            else:
                self.flash[offset:offset + length] = data
            self.written.append(offset)
            self.pending = None
            self.ack = True
            return len(data)
        if not data:
            return 0
        assert len(data) == 32
        magic, _, opcode, _, _, transfer = struct.unpack_from('<IIBBHI', data)
        assert magic == installer.MAGIC
        address, length = struct.unpack_from('<II', data, 16)
        offset = address - installer.FLASH_BASE
        if opcode == 0x84:
            if offset == installer.APP_OFFSET:
                self.inbox = self.first[:length]
            else:
                self.inbox = self.flash[offset:offset + length]
            assert transfer == length
        elif opcode == 0x03:
            assert installer.APP_OFFSET <= offset < installer.STAGE_OFFSET
            if self.fail_after is not None and len(self.written) >= self.fail_after:
                raise OSError('injected power loss')
            self.flash[offset:offset + length] = b'\xff' * length
            if offset == installer.APP_OFFSET:
                self.first = bytearray(b'\xff' * length)
            self.ack = True
        elif opcode == 0x05:
            assert installer.APP_OFFSET <= offset < installer.STAGE_OFFSET
            assert transfer == length
            self.pending = (address, length)
        elif opcode == 0x02:
            self.flash[installer.APP_OFFSET:installer.APP_OFFSET + installer.SECTOR] = self.first
            self.rebooted = True
            self.ack = True
        else:
            raise AssertionError(f'unexpected command {opcode}')
        return len(data)

    def read(self, endpoint, size, timeout):
        assert endpoint == 0x81 and timeout == 5000
        if self.inbox:
            result = self.inbox[:min(size, 64)]
            del self.inbox[:len(result)]
            return result
        if self.ack:
            self.ack = False
            return b''
        raise AssertionError('unexpected read')


def link_for(device):
    link = installer.HojaLink.__new__(installer.HojaLink)
    link.device = device
    link.token = 1
    return link


class ClosedShellTests(unittest.TestCase):
    def test_reviewed_channel_trace_release_is_reachable_from_cli(self):
        help_text = subprocess.check_output([sys.executable, str(path), '--help'], text=True)
        self.assertIn('wake-grip-diagnostic-1798534804', help_text)

    def test_reviewed_diagnostic_transition_and_application(self):
        fields = ('SOURCE_PAIR', 'TARGET_PAIR', 'SOURCE_VERSION', 'TARGET_VERSION',
                  'EXPECTED_UF2', 'EXPECTED_BIN', 'PACKAGE_DIR', 'CANDIDATE_DIR',
                  'PRIVATE_BEFORE', 'CANDIDATE_UF2_NAME', 'CANDIDATE_BIN_NAME',
                  'EXPECTED_EMBEDDED_BOOT')
        original = {name: getattr(installer, name) for name in fields}
        try:
            installer.select_release('wake-grip-diagnostic-1798534800')
            self.assertEqual(installer.SOURCE_PAIR, 'wake-repair-1798360006-b005')
            self.assertEqual(installer.TARGET_PAIR, 'wake-grip-diagnostic-1798534800-b005')
            self.assertEqual((installer.SOURCE_VERSION, installer.TARGET_VERSION),
                             (1798360006, 1798534800))
            local = path.parents[1] / 'GCU-R4K-Local'
            if (local / installer.CANDIDATE_DIR / 'candidate.json').is_file():
                app = installer.candidate_image(local)
                self.assertGreater(len(app), 0)
                self.assertLess(len(app), installer.STAGE_OFFSET - installer.APP_OFFSET)
                self.assertEqual(hashlib.sha256(app).hexdigest(),
                                 '789667f3abdd0a3e27f4718f7b1898b209fb6c4791128981a3d1c719fcf28eed')
        finally:
            for name, value in original.items():
                setattr(installer, name, value)

    def test_reviewed_followup_transition_and_application(self):
        fields = ('SOURCE_PAIR', 'TARGET_PAIR', 'SOURCE_VERSION', 'TARGET_VERSION',
                  'EXPECTED_UF2', 'EXPECTED_BIN', 'PACKAGE_DIR', 'CANDIDATE_DIR',
                  'PRIVATE_BEFORE', 'CANDIDATE_UF2_NAME', 'CANDIDATE_BIN_NAME',
                  'EXPECTED_EMBEDDED_BOOT')
        original = {name: getattr(installer, name) for name in fields}
        try:
            installer.select_release('wake-grip-diagnostic-1798534801')
            self.assertEqual(installer.SOURCE_PAIR, 'wake-grip-diagnostic-1798534800-b005')
            self.assertEqual(installer.TARGET_PAIR, 'wake-grip-diagnostic-1798534801-b005')
            self.assertEqual((installer.SOURCE_VERSION, installer.TARGET_VERSION),
                             (1798534800, 1798534801))
            local = path.parents[1] / 'GCU-R4K-Local'
            if (local / installer.CANDIDATE_DIR / 'candidate.json').is_file():
                app = installer.candidate_image(local)
                self.assertEqual(hashlib.sha256(app).hexdigest(),
                                 '9ca67a8b0c91baf8119ccfb2c8ba3cb1d556b09a3dbc0f7b538f3f752d5e3467')
        finally:
            for name, value in original.items():
                setattr(installer, name, value)

    def test_reviewed_cue_fix_transition_and_application(self):
        fields = ('SOURCE_PAIR', 'TARGET_PAIR', 'SOURCE_VERSION', 'TARGET_VERSION',
                  'EXPECTED_UF2', 'EXPECTED_BIN', 'PACKAGE_DIR', 'CANDIDATE_DIR',
                  'PRIVATE_BEFORE', 'CANDIDATE_UF2_NAME', 'CANDIDATE_BIN_NAME',
                  'EXPECTED_EMBEDDED_BOOT')
        original = {name: getattr(installer, name) for name in fields}
        try:
            installer.select_release('wake-grip-diagnostic-1798534802')
            self.assertEqual(installer.SOURCE_PAIR, 'wake-grip-diagnostic-1798534801-b005')
            self.assertEqual(installer.TARGET_PAIR, 'wake-grip-diagnostic-1798534802-b005')
            self.assertEqual((installer.SOURCE_VERSION, installer.TARGET_VERSION),
                             (1798534801, 1798534802))
            local = path.parents[1] / 'GCU-R4K-Local'
            if (local / installer.CANDIDATE_DIR / 'candidate.json').is_file():
                app = installer.candidate_image(local)
                self.assertGreater(len(app), 0)
                self.assertLess(len(app), installer.STAGE_OFFSET - installer.APP_OFFSET)
        finally:
            for name, value in original.items():
                setattr(installer, name, value)

    def test_reviewed_cue_hold_transition_and_application(self):
        fields = ('SOURCE_PAIR', 'TARGET_PAIR', 'SOURCE_VERSION', 'TARGET_VERSION',
                  'EXPECTED_UF2', 'EXPECTED_BIN', 'PACKAGE_DIR', 'CANDIDATE_DIR',
                  'PRIVATE_BEFORE', 'CANDIDATE_UF2_NAME', 'CANDIDATE_BIN_NAME',
                  'EXPECTED_EMBEDDED_BOOT')
        original = {name: getattr(installer, name) for name in fields}
        try:
            installer.select_release('wake-grip-diagnostic-1798534803')
            self.assertEqual(installer.SOURCE_PAIR, 'wake-grip-diagnostic-1798534802-b005')
            self.assertEqual(installer.TARGET_PAIR, 'wake-grip-diagnostic-1798534803-b005')
            self.assertEqual((installer.SOURCE_VERSION, installer.TARGET_VERSION),
                             (1798534802, 1798534803))
            local = path.parents[1] / 'GCU-R4K-Local'
            if (local / installer.CANDIDATE_DIR / 'candidate.json').is_file():
                app = installer.candidate_image(local)
                self.assertGreater(len(app), 0)
                self.assertLess(len(app), installer.STAGE_OFFSET - installer.APP_OFFSET)
        finally:
            for name, value in original.items():
                setattr(installer, name, value)

    def test_reviewed_channel_trace_transition_and_application(self):
        fields = ('SOURCE_PAIR', 'TARGET_PAIR', 'SOURCE_VERSION', 'TARGET_VERSION',
                  'EXPECTED_UF2', 'EXPECTED_BIN', 'PACKAGE_DIR', 'CANDIDATE_DIR',
                  'PRIVATE_BEFORE', 'CANDIDATE_UF2_NAME', 'CANDIDATE_BIN_NAME',
                  'EXPECTED_EMBEDDED_BOOT')
        original = {name: getattr(installer, name) for name in fields}
        try:
            installer.select_release('wake-grip-diagnostic-1798534804')
            self.assertEqual(installer.SOURCE_PAIR, 'wake-grip-diagnostic-1798534803-b005')
            self.assertEqual(installer.TARGET_PAIR, 'wake-grip-diagnostic-1798534804-b005')
            self.assertEqual((installer.SOURCE_VERSION, installer.TARGET_VERSION),
                             (1798534803, 1798534804))
            local = path.parents[1] / 'GCU-R4K-Local'
            if (local / installer.CANDIDATE_DIR / 'candidate.json').is_file():
                app = installer.candidate_image(local)
                self.assertGreater(len(app), 0)
                self.assertLess(len(app), installer.STAGE_OFFSET - installer.APP_OFFSET)
        finally:
            for name, value in original.items():
                setattr(installer, name, value)

    def test_reviewed_visible_cue_transition_skips_uninstalled_4804(self):
        fields = ('SOURCE_PAIR', 'TARGET_PAIR', 'SOURCE_VERSION', 'TARGET_VERSION',
                  'EXPECTED_UF2', 'EXPECTED_BIN', 'PACKAGE_DIR', 'CANDIDATE_DIR',
                  'PRIVATE_BEFORE', 'CANDIDATE_UF2_NAME', 'CANDIDATE_BIN_NAME',
                  'EXPECTED_EMBEDDED_BOOT')
        original = {name: getattr(installer, name) for name in fields}
        try:
            installer.select_release('wake-grip-diagnostic-1798534805')
            self.assertEqual(installer.SOURCE_PAIR, 'wake-grip-diagnostic-1798534803-b005')
            self.assertEqual(installer.TARGET_PAIR, 'wake-grip-diagnostic-1798534805-b005')
            self.assertEqual((installer.SOURCE_VERSION, installer.TARGET_VERSION),
                             (1798534803, 1798534805))
            self.assertEqual(installer.EXPECTED_BIN,
                             '05bc299578a281ddb9bce6633e68f1391b6a089ac8de6aa487155690d5df84b6')
            local = path.parents[1] / 'GCU-R4K-Local'
            if (local / installer.CANDIDATE_DIR / 'candidate.json').is_file():
                app = installer.candidate_image(local)
                self.assertGreater(len(app), 0)
                self.assertLess(len(app), installer.STAGE_OFFSET - installer.APP_OFFSET)
        finally:
            for name, value in original.items():
                setattr(installer, name, value)

    def test_4805_allows_only_documented_volatile_idle_policy_marker(self):
        old_version = installer.TARGET_VERSION
        try:
            installer.TARGET_VERSION = 1798534805
            before = (bytes(64),) + tuple(bytes(i + 1) for i in range(8))
            expected = installer.expected_postinstall_blocks(before)
            self.assertEqual(expected[0][:53], before[0][:53])
            self.assertEqual(expected[0][53:57], b'GID1')
            self.assertEqual(expected[1:], before[1:])
            self.assertNotEqual(expected[0], before[0])
            other = bytearray(expected[0]); other[52] = 1
            self.assertNotEqual(bytes(other), expected[0])
            foreign = bytearray(before[0]); foreign[53] = ord('X')
            self.assertEqual(installer.expected_postinstall_blocks((bytes(foreign),) + before[1:]),
                             (bytes(foreign),) + before[1:])
            installer.TARGET_VERSION = 1798534803
            self.assertEqual(installer.expected_postinstall_blocks(before), before)
        finally:
            installer.TARGET_VERSION = old_version

    def test_reviewed_repair_transition_is_pinned(self):
        original = (installer.SOURCE_PAIR, installer.TARGET_PAIR, installer.SOURCE_VERSION,
                    installer.TARGET_VERSION, installer.EXPECTED_UF2, installer.EXPECTED_BIN,
                    installer.PACKAGE_DIR, installer.CANDIDATE_DIR, installer.PRIVATE_BEFORE)
        try:
            installer.select_release('wake-repair-1798360006')
            self.assertEqual((installer.SOURCE_VERSION, installer.TARGET_VERSION),
                             (1798360005, 1798360006))
            self.assertEqual(installer.SOURCE_PAIR,
                             'experimental-installed-hotfix-1798360005-b005')
            self.assertEqual(installer.TARGET_PAIR, 'wake-repair-1798360006-b005')
            self.assertEqual(len(installer.EXPECTED_UF2), 64)
            self.assertEqual(len(installer.EXPECTED_BIN), 64)
            with self.assertRaises(ValueError):
                installer.select_release('unknown')
        finally:
            (installer.SOURCE_PAIR, installer.TARGET_PAIR, installer.SOURCE_VERSION,
             installer.TARGET_VERSION, installer.EXPECTED_UF2, installer.EXPECTED_BIN,
             installer.PACKAGE_DIR, installer.CANDIDATE_DIR, installer.PRIVATE_BEFORE) = original

    def test_readback_and_protected_regions(self):
        device = FlashDevice()
        link = link_for(device)
        app = bytes(range(256)) * 33
        boot = installer.digest(link.read(0, installer.BOOT_SIZE))
        top = installer.digest(link.read(installer.TOP_OFFSET,
                                         installer.FLASH_SIZE - installer.TOP_OFFSET))
        link.write_app(app)
        self.assertTrue(all(installer.APP_OFFSET <= at < installer.STAGE_OFFSET
                            for at in device.written))
        self.assertEqual(installer.digest(link.read(0, installer.BOOT_SIZE)), boot)
        self.assertEqual(installer.digest(link.read(installer.TOP_OFFSET,
                                                    installer.FLASH_SIZE - installer.TOP_OFFSET)), top)
        self.assertEqual(device.flash[installer.APP_OFFSET], 0xff)
        link.reboot()
        self.assertTrue(device.rebooted)
        self.assertEqual(device.flash[installer.APP_OFFSET:installer.APP_OFFSET + len(app)], app)

    def test_interrupted_write_leaves_bootloader_and_private_area(self):
        app = b'W' * (installer.SECTOR * 4)
        for cut_after in range(4):
            with self.subTest(cut_after=cut_after):
                device = FlashDevice(fail_after=cut_after)
                link = link_for(device)
                with self.assertRaisesRegex(OSError, 'injected power loss'):
                    link.write_app(app)
                self.assertEqual(device.flash[:installer.BOOT_SIZE],
                                 b'B' * installer.BOOT_SIZE)
                self.assertEqual(device.flash[installer.TOP_OFFSET:],
                                 b'P' * (installer.FLASH_SIZE - installer.TOP_OFFSET))
                self.assertEqual(device.flash[installer.APP_OFFSET],
                                 ord('A') if cut_after == 0 else 0xff)
                self.assertFalse(device.rebooted)
                # A reconnect can restart the same app-only transfer, without
                # needing the old application or touching protected flash.
                device.fail_after = None
                link_for(device).write_app(app)
                link_for(device).reboot()
                self.assertEqual(device.flash[installer.APP_OFFSET:
                                              installer.APP_OFFSET + len(app)], app)
                self.assertEqual(device.flash[:installer.BOOT_SIZE],
                                 b'B' * installer.BOOT_SIZE)
                self.assertEqual(device.flash[installer.TOP_OFFSET:],
                                 b'P' * (installer.FLASH_SIZE - installer.TOP_OFFSET))

    def test_installed_bootloader_fingerprint(self):
        with self.assertRaisesRegex(ValueError, 'differs'):
            installer.verify_installed_bootloader(b'B' * installer.BOOT_SIZE)

    def test_rejects_image_past_stage_header(self):
        device = FlashDevice()
        with self.assertRaises(ValueError):
            link_for(device).write_app(b'X' * (installer.STAGE_OFFSET - installer.APP_OFFSET + 1))
        self.assertEqual(device.written, [])

    def test_private_resume_receipt_detects_tampering(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            directory = root / installer.PRIVATE_BEFORE
            directory.mkdir(mode=0o700)
            boot = b'B' * installer.BOOT_SIZE
            top = b'P' * (installer.FLASH_SIZE - installer.TOP_OFFSET)
            expected = installer.save_receipt(root, (0, (1, 1)), boot, top)
            actual, topology = installer.load_receipt(root)
            self.assertEqual((actual, topology), (expected, (0, (1, 1))))
            self.assertEqual((directory / 'top.bin').stat().st_mode & 0o777, 0o600)
            with self.assertRaises(ValueError):
                installer.save_receipt(root, (0, (1, 1)), boot, top)
            (directory / 'top.bin').write_bytes(top[:-1] + b'Q')
            with self.assertRaisesRegex(ValueError, 'integrity'):
                installer.load_receipt(root)


if __name__ == '__main__':
    unittest.main()
