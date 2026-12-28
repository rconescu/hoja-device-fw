"""No-device checks for the ROM read-only pool backup command stream."""

import importlib.util
import os
from pathlib import Path
import struct
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-picoboot-read.py"
SPEC = importlib.util.spec_from_file_location("gcu_picoboot_read", SOURCE)
READER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(READER)


class FakeLink:
    def __init__(self, short=False):
        self.commands = []
        self.acks = 0
        self.pending = 0
        self.short = short

    def write(self, data):
        if data == b"\0":
            assert self.pending == 0
            self.acks += 1
            return
        assert self.pending == 0 and len(data) == 32
        magic, token, operation, argument_length, reserved, transfer, address, size = \
            struct.unpack_from("<IIBBHIII", data)
        assert (magic, operation, argument_length, reserved, transfer, size) == \
               (READER.MAGIC, READER.READ, 8, 0, READER.SECTOR_SIZE, READER.SECTOR_SIZE)
        assert token == len(self.commands) + 1
        assert address == READER.FLASH_BASE + READER.TOP_OFFSET + \
               len(self.commands) * READER.SECTOR_SIZE
        assert data[24:] == bytes(8)
        self.commands.append(data)
        self.pending = size

    def read(self, length):
        if self.short:
            return b""
        chunk = bytes([len(self.commands)]) * min(length, self.pending, 1024)
        self.pending -= len(chunk)
        return chunk


class PicobootReadTests(unittest.TestCase):
    def test_only_bounded_rom_reads_and_completion_transfers(self):
        link = FakeLink()
        result = READER.read_top(link)
        self.assertEqual(len(result), READER.TOP_SIZE)
        self.assertEqual(len(link.commands), READER.TOP_SIZE // READER.SECTOR_SIZE)
        self.assertEqual(link.acks, len(link.commands))
        self.assertEqual(result[:4], bytes([1]) * 4)
        self.assertEqual(result[-4:], bytes([16]) * 4)

    def test_short_read_fails_without_backup(self):
        with self.assertRaisesRegex(ValueError, "short"):
            READER.read_top(FakeLink(short=True))

    def test_private_destination_and_permissions(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            private = root / "GCU-R4K-Local"
            private.mkdir()
            data = bytes(READER.TOP_SIZE)
            output = private / "pool.bin"
            digest = READER.save_private(output, data, root)
            self.assertEqual(len(digest), 64)
            self.assertEqual(output.read_bytes(), data)
            self.assertEqual(os.stat(output).st_mode & 0o777, 0o600)
            sidecar = private / "pool.bin.sha256"
            self.assertEqual(sidecar.read_text(), digest + "\n")
            self.assertEqual(os.stat(sidecar).st_mode & 0o777, 0o600)
            with self.assertRaises(FileExistsError):
                READER.save_private(output, data, root)
            collision = private / "collision.bin"
            (private / "collision.bin.sha256").write_text("occupied")
            with self.assertRaises(FileExistsError):
                READER.save_private(collision, data, root)
            self.assertFalse(collision.exists())
            with self.assertRaisesRegex(ValueError, "public source"):
                READER.save_private(root / "tracked.bin", data, root)
            outside_checkout = root / "standalone"
            outside_checkout.mkdir()
            self.assertEqual(len(READER.save_private(outside_checkout / "pool.bin", data, None)), 64)


if __name__ == "__main__":
    unittest.main()
