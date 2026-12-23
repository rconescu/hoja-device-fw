import hashlib
from pathlib import Path
import struct
import tempfile
import unittest

import calibration
import recover


class StockController:
    def __init__(self, version=calibration.FIRMWARE, corrupt=None):
        self.firmware = bytearray(802)
        self.firmware[:7] = b"GCU-R4K"
        struct.pack_into("<I", self.firmware, 704, version)
        self.memory = {index: bytearray(b"\x11" + bytes(length - 1))
                       for index, length in calibration.BLOCKS.values()}
        self.persisted = {index: bytes(data) for index, data in self.memory.items()}
        self.responses = []
        self.writes = []
        self.corrupt = corrupt

    def read(self):
        return self.responses.pop(0)

    def write(self, data):
        report, block = data[:2]
        self.writes.append(data)
        if report in (calibration.READ_STATIC, calibration.READ_CONFIG):
            payload = self.firmware if report == calibration.READ_STATIC else self.memory[block]
            for offset in range(0, len(payload), 32):
                chunk = payload[offset:offset + 32]
                self.responses.append(bytes((report, block, len(chunk), offset // 32)) + chunk)
            self.responses.append(bytes((report, block, 0, 0xFF)))
        elif report == calibration.WRITE_CONFIG and data[2]:
            offset = data[3] * 32
            self.memory[block][offset:offset + data[2]] = data[4:]
            if self.corrupt == block and offset == 0:
                self.memory[block][1] ^= 1
        elif report == calibration.COMMAND:
            assert data == bytes((4, 0, 0xFF))
            self.persisted = {index: bytes(block) for index, block in self.memory.items()}
            self.responses.append(bytes((4, 0, 0xFF, 1)))


class CalibrationTest(unittest.TestCase):
    def setUp(self):
        self.target = {name: b"\x11" + b"\xAA" * (length - 1)
                       for name, (_, length) in calibration.BLOCKS.items()}

    def test_restore_and_verify_after_simulated_restart(self):
        dev = StockController()
        self.assertEqual(calibration.restore(dev, self.target, apply=True), list(calibration.BLOCKS))
        self.assertEqual(sum(data[0] == calibration.COMMAND for data in dev.writes), 1)
        rebooted = StockController()
        rebooted.memory = dev.persisted
        self.assertEqual(calibration.restore(rebooted, self.target), [])

    def test_compare_never_saves(self):
        dev = StockController()
        self.assertEqual(len(calibration.restore(dev, self.target)), 3)
        self.assertTrue(all(data[0] in (calibration.READ_STATIC, calibration.READ_CONFIG)
                            for data in dev.writes))

    def test_wrong_device_version_stops_before_writes(self):
        dev = StockController(version=1794646069)
        with self.assertRaisesRegex(ValueError, "first"):
            calibration.restore(dev, self.target, apply=True)
        self.assertTrue(all(data[0] == calibration.READ_STATIC for data in dev.writes))

    def test_corruption_prevents_persistent_save(self):
        dev = StockController(corrupt=2)
        with self.assertRaisesRegex(ValueError, "before save"):
            calibration.restore(dev, self.target, apply=True)
        self.assertFalse(any(data[0] == calibration.COMMAND for data in dev.writes))

    def test_invalid_backup_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            for name, data in self.target.items():
                (path / f"{name}.bin").write_bytes(data)
            self.assertEqual(calibration.load_backup(path), self.target)
            (path / "imu.bin").write_bytes(b"\x14" + self.target["imu"][1:])
            with self.assertRaisesRegex(ValueError, "imu"):
                calibration.load_backup(path)


def uf2(address):
    return (struct.pack("<8I", 0x0A324655, 0x9E5D5157, 0x2000, address, 256, 0, 1, 0xE48BFF56)
            + bytes(476) + struct.pack("<I", 0x0AB16F30))


class PackageTest(unittest.TestCase):
    def test_integrity_and_ram_destination(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            ram = "ram-recovery/gcu-r4k-radio-recovery.uf2"
            files = {
                ram: uf2(0x20000000),
                "rp2040/gcu_1.uf2": uf2(0x10000000),
                "gcu-r4k-installed-release/gcu_r4k.uf2": uf2(0x10000000),
            }
            for folder, app in recover.CHANNELS.values():
                for name in (*recover.IMAGES, app):
                    files[f"{folder}/{name}"] = b"fixture"
            for name, data in files.items():
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)

            def checksums():
                (root / "SHA256SUMS").write_text("".join(
                    f"{hashlib.sha256(data).hexdigest()}  {name}\n" for name, data in files.items()))

            checksums()
            self.assertEqual(recover.verify(root), len(files))
            (root / ram).write_bytes(uf2(0x10000000))
            with self.assertRaisesRegex(ValueError, "Integrity"):
                recover.verify(root)
            files[ram] = (root / ram).read_bytes()
            checksums()
            with self.assertRaisesRegex(ValueError, "address range"):
                recover.verify(root)

    def test_radio_plan_uses_only_three_vendor_ranges(self):
        command = recover.radio_command(Path("/release"), "/dev/cu.usbserial-test", "original")
        self.assertEqual(command[-6:], [
            "0x1000", "/release/esp32-installed-release/bootloader.bin",
            "0x8000", "/release/esp32-installed-release/partition-table.bin",
            "0x10000", "/release/esp32-installed-release/ESP32.bin",
        ])
        self.assertIn("no_reset", command)
        self.assertNotIn("--erase-all", command)


if __name__ == "__main__":
    unittest.main()
