"""Private receipt and live-ROM matching without a physical device."""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-top-backup-identity.py"
SPEC = importlib.util.spec_from_file_location("gcu_top_backup_identity_test", SOURCE)
IDENTITY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(IDENTITY)


class FakeROM:
    def __init__(self, top, flash_id="1020304050607080"):
        self.top = top
        self.flash_id = flash_id
        self.calls = []

    def verify_rom(self):
        self.calls.append("rom")

    def read_top(self):
        self.calls.append("top")
        return self.top

    def read_flash_id(self):
        self.calls.append("id")
        return self.flash_id


class TopBackupIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.backup = bytes([0xA5]) * IDENTITY.TOP_SIZE
        self.path = Path(self.temp.name) / "top.bin"
        self.path.write_bytes(self.backup)
        self.path.chmod(0o600)
        self.digest = hashlib.sha256(self.backup).hexdigest()
        self.checksum = Path(str(self.path) + ".sha256")
        self.checksum.write_text(self.digest + "\n")
        self.checksum.chmod(0o600)
        self.flash_id = "1020304050607080"

    def args(self):
        return argparse.Namespace(backup=self.path, backup_sha256=None,
                                  picotool="tool", picotool_sha256="a" * 64,
                                  libusb="libusb", libusb_sha256="b" * 64,
                                  bus=3, ports=[2, 4], volume="RPI-RP2",
                                  execute_ram_id_probe=True)

    def test_private_receipt_round_trip_and_fail_closed_changes(self):
        receipt = IDENTITY.create_receipt(self.path, self.digest, self.flash_id)
        self.assertEqual(os.stat(receipt).st_mode & 0o777, 0o600)
        self.assertEqual(IDENTITY.read_receipt(self.path, self.digest), self.flash_id)
        with self.assertRaises(FileExistsError):
            IDENTITY.create_receipt(self.path, self.digest, self.flash_id)
        with self.assertRaisesRegex(ValueError, "differs"):
            IDENTITY.read_receipt(self.path, "0" * 64)
        receipt.chmod(0o644)
        with self.assertRaisesRegex(ValueError, "owner-only"):
            IDENTITY.read_receipt(self.path, self.digest)
        receipt.chmod(0o600)
        receipt.write_text('{"schema":1,"device":"GCU-R4K","backup_sha256":"bad","flash_id":"0"}\n')
        with self.assertRaisesRegex(ValueError, "differs"):
            IDENTITY.read_receipt(self.path, self.digest)

    def test_rejects_invalid_id_public_destination_and_modified_backup(self):
        for flash_id in ("0" * 16, "f" * 16, "123", "A" * 16):
            with self.assertRaisesRegex(ValueError, "flash ID"):
                IDENTITY.create_receipt(self.path, self.digest, flash_id)
        with self.assertRaisesRegex(ValueError, "public source"):
            IDENTITY.create_receipt(self.path, self.digest, self.flash_id,
                                    checkout=Path(self.temp.name))
        self.path.write_bytes(self.backup[:-1])
        with self.assertRaisesRegex(ValueError, "size or SHA-256"):
            IDENTITY.create_receipt(self.path, self.digest, self.flash_id)
        self.assertFalse(IDENTITY.receipt_path(self.path).exists())

    def test_canonical_receipt_rejects_extra_or_duplicate_fields(self):
        receipt = IDENTITY.receipt_path(self.path)
        payload = {"schema": 1, "device": "GCU-R4K", "backup_sha256": self.digest,
                   "flash_id": self.flash_id, "secret": "unexpected"}
        receipt.write_text(json.dumps(payload) + "\n")
        receipt.chmod(0o600)
        with self.assertRaisesRegex(ValueError, "differs"):
            IDENTITY.read_receipt(self.path, self.digest)
        receipt.write_text('{"schema":1,"schema":1}')
        with self.assertRaisesRegex(ValueError, "differs"):
            IDENTITY.read_receipt(self.path, self.digest)

    def test_bind_reads_same_top_before_and_after_ram_probe(self):
        rom = FakeROM(self.backup)
        path = IDENTITY.bind(self.args(), backend_factory=lambda *_, **__: rom,
                             prompt=lambda _: "GCU-R4K")
        self.assertEqual(rom.calls, ["rom", "top", "top", "id", "top"])
        self.assertEqual(IDENTITY.read_receipt(self.path, self.digest), self.flash_id)
        self.assertEqual(path, IDENTITY.receipt_path(self.path))

    def test_bind_refuses_mismatch_without_creating_receipt(self):
        args = self.args()
        args.execute_ram_id_probe = False
        with self.assertRaisesRegex(ValueError, "execute-ram-id-probe"):
            IDENTITY.bind(args, backend_factory=lambda *_, **__: self.fail("ROM opened"))
        args.execute_ram_id_probe = True
        changed = bytearray(self.backup)
        changed[0] ^= 1
        rom = FakeROM(bytes(changed))
        with self.assertRaisesRegex(ValueError, "does not match"):
            IDENTITY.bind(args, backend_factory=lambda *_, **__: rom,
                          prompt=lambda _: "GCU-R4K")
        self.assertNotIn("id", rom.calls)
        self.assertFalse(IDENTITY.receipt_path(self.path).exists())
        with self.assertRaisesRegex(ValueError, "board identity"):
            IDENTITY.bind(args, backend_factory=lambda *_, **__: self.fail("ROM opened"),
                          prompt=lambda _: "no")


if __name__ == "__main__":
    unittest.main()
