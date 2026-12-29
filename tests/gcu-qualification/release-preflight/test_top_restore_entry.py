"""Entry-point qualification using only fake ROM and temporary private files."""

import argparse
import hashlib
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest
import zlib


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-top-restore-experimental.py"
SPEC = importlib.util.spec_from_file_location("gcu_top_restore_entry", SOURCE)
ENTRY = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = ENTRY
SPEC.loader.exec_module(ENTRY)
IDENTITY = ENTRY._sibling("gcu-top-backup-identity.py", "gcu_top_trial_test_identity")
TRIAL = ENTRY._sibling("gcu-private-sector-trial.py", "gcu_top_trial_test_sequence")


class FakeBackend:
    def __init__(self, current, ask, flash_id="1020304050607080"):
        self.current = bytearray(current)
        self.ask = ask
        self.calls = []
        self.flash_id = flash_id
        self.expected_flash_id = None

    def verify_rom(self):
        self.calls.append("rom")

    def read_top(self):
        self.calls.append("top")
        return bytes(self.current)

    def read_flash_id(self):
        self.calls.append("id")
        return self.flash_id

    def require_flash_id(self, expected):
        self.expected_flash_id = expected

    def confirm_top_write(self, changed):
        if self.expected_flash_id is not None and \
                self.read_flash_id() != self.expected_flash_id:
            raise ValueError("Private backup belongs to a different flash device")
        self.calls.append(("consent", changed))
        phrase = "RESTORE GCU-R4K PRIVATE TOP"
        if self.ask("Type " + phrase + ": ") != phrase:
            raise ValueError("Owner canceled")

    def confirm_stale_trial_pair(self, sector, trial, original):
        self.calls.append(("trial-consent", sector))
        phrase = "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR"
        if self.ask("Type " + phrase + ": ") != phrase:
            raise ValueError("Owner canceled")

    def write_sector(self, offset, data):
        self.calls.append(("write", offset))
        index = offset - 0xF0000
        self.current[index:index + 4096] = data

    def read_sector(self, offset):
        self.calls.append(("read", offset))
        index = offset - 0xF0000
        return bytes(self.current[index:index + 4096])


class RestoreEntryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="gcu-private-restore-test-")
        self.addCleanup(self.temp.cleanup)
        self.backup = bytes([0xA5]) * ENTRY.TOP_SIZE
        self.path = Path(self.temp.name) / "private-top.bin"
        self.path.write_bytes(self.backup)
        self.path.chmod(0o600)
        self.digest = hashlib.sha256(self.backup).hexdigest()
        self.args = argparse.Namespace(
            backup=self.path, backup_sha256=self.digest, picotool="picotool",
            picotool_sha256="a" * 64, libusb="libusb", libusb_sha256="b" * 64,
            bus=1, ports=[2, 3], volume="/Volumes/RPI-RP2", execute_private_restore=True)

    def bind_receipt(self):
        return IDENTITY.create_receipt(self.path, self.digest, "1020304050607080")

    def test_two_sector_restore_with_owner_identity_and_write_consent(self):
        self.bind_receipt()
        current = bytearray(self.backup)
        current[0] ^= 1
        current[-1] ^= 1
        prompts = []
        backend = None

        def ask(message):
            prompts.append(message)
            return "GCU-R4K" if len(prompts) == 1 else "RESTORE GCU-R4K PRIVATE TOP"

        def factory(*args, **kwargs):
            nonlocal backend
            self.assertEqual((args[4], args[5]), (1, [2, 3]))
            backend = FakeBackend(current, kwargs["ask"])
            return backend

        result = ENTRY.restore(self.args, backend_factory=factory, prompt=ask)
        self.assertEqual(result, {"sectors_restored": 2, "verified_sha256": self.digest})
        self.assertEqual(backend.current, self.backup)
        self.assertEqual(len(prompts), 2)
        self.assertEqual([entry for entry in backend.calls if isinstance(entry, tuple) and
                          entry[0] == "write"], [("write", 0xF0000), ("write", 0xFF000)])

    def test_rejections_happen_before_backend(self):
        def forbidden(*args, **kwargs):
            self.fail("ROM backend must not open")

        self.args.execute_private_restore = False
        with self.assertRaisesRegex(ValueError, "execute-private-restore"):
            ENTRY.restore(self.args, backend_factory=forbidden, prompt=forbidden)
        self.args.execute_private_restore = True
        self.args.backup_sha256 = "0" * 64
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            ENTRY.restore(self.args, backend_factory=forbidden, prompt=forbidden)
        self.args.backup_sha256 = self.digest
        self.path.chmod(0o644)
        with self.assertRaisesRegex(ValueError, "chmod 600"):
            ENTRY.restore(self.args, backend_factory=forbidden, prompt=forbidden)
        self.path.chmod(0o600)
        receipt = self.bind_receipt()
        self.args.ports = [-1]
        with self.assertRaisesRegex(ValueError, "USB bus"):
            ENTRY.restore(self.args, backend_factory=forbidden, prompt=forbidden)
        self.args.ports = [2, 3]
        receipt.unlink()
        with self.assertRaisesRegex(ValueError, "device-bound"):
            ENTRY.restore(self.args, backend_factory=forbidden, prompt=forbidden)
        self.bind_receipt()
        with self.assertRaisesRegex(ValueError, "board identity"):
            ENTRY.restore(self.args, backend_factory=forbidden, prompt=lambda _: "no")

    def test_private_checksum_sidecar_can_replace_manual_digest(self):
        sidecar = Path(str(self.path) + ".sha256")
        sidecar.write_text(self.digest + "\n")
        sidecar.chmod(0o600)
        self.args.backup_sha256 = None
        self.bind_receipt()
        backend = FakeBackend(self.backup, lambda _: self.fail("No write consent for no-op"))
        result = ENTRY.restore(self.args, backend_factory=lambda *_, **__: backend,
                               prompt=lambda _: "GCU-R4K")
        self.assertEqual(result["sectors_restored"], 0)
        self.assertEqual(result["verified_sha256"], self.digest)
        self.args.backup_sha256 = "0" * 64
        with self.assertRaisesRegex(ValueError, "differs"):
            ENTRY.restore(self.args, backend_factory=lambda *_, **__: backend,
                          prompt=lambda _: "GCU-R4K")
        self.args.backup_sha256 = None
        sidecar.chmod(0o644)
        with self.assertRaisesRegex(ValueError, "owner-only"):
            ENTRY.restore(self.args, backend_factory=lambda *_, **__: backend,
                          prompt=lambda _: "GCU-R4K")

    def test_symlink_and_short_backup_are_rejected(self):
        link = Path(self.temp.name) / "link.bin"
        link.symlink_to(self.path)
        self.args.backup = link
        with self.assertRaisesRegex(ValueError, "regular private backup"):
            ENTRY.restore(self.args, backend_factory=None, prompt=lambda _: "GCU-R4K")
        self.args.backup = self.path
        self.path.write_bytes(self.backup[:-1])
        with self.assertRaisesRegex(ValueError, "64 KiB"):
            ENTRY.restore(self.args, backend_factory=None, prompt=lambda _: "GCU-R4K")

    def test_private_receipt_checks_flash_id_before_any_write(self):
        self.bind_receipt()
        current = bytearray(self.backup)
        current[0] ^= 1
        wrong = FakeBackend(current, lambda _: self.fail("Write consent requested"),
                            flash_id="1020304050607081")
        with self.assertRaisesRegex(ValueError, "different flash device"):
            ENTRY.restore(self.args, backend_factory=lambda *_, **__: wrong,
                          prompt=lambda _: "GCU-R4K")
        self.assertEqual(wrong.calls, ["rom", "id"])
        self.assertEqual(wrong.current, current)

        prompts = []
        def ask(message):
            prompts.append(message)
            return "GCU-R4K" if len(prompts) == 1 else "RESTORE GCU-R4K PRIVATE TOP"
        right = FakeBackend(current, ask)
        result = ENTRY.restore(self.args, backend_factory=lambda *_, **__: right, prompt=ask)
        self.assertEqual(result["sectors_restored"], 1)
        self.assertEqual(right.calls.count("id"), 2)
        self.assertEqual(right.current, self.backup)

    def test_private_receipt_is_fail_closed_before_backend(self):
        identity = ENTRY._sibling("gcu-top-backup-identity.py", "gcu_entry_identity_bad")
        receipt = identity.create_receipt(self.path, self.digest, "1020304050607080")
        receipt.write_text("{}\n")
        with self.assertRaisesRegex(ValueError, "receipt differs"):
            ENTRY.restore(self.args, backend_factory=lambda *_, **__: self.fail("ROM opened"),
                          prompt=lambda _: "GCU-R4K")

    def test_stale_trial_requires_bound_receipt_and_restores_exact_top(self):
        top = bytearray([0xFF] * TRIAL.TOP_SIZE)
        for sector, record_id in enumerate([0] * 4 + [1] * 4 + [2, 3, 4, 6]):
            payload = bytes((record_id, sector))
            at = sector * TRIAL.SECTOR_SIZE
            top[at:at + TRIAL.HEADER.size] = TRIAL.HEADER.pack(
                TRIAL.MAGIC, record_id, 0, sector + 1, len(payload), zlib.crc32(payload))
            top[at + TRIAL.HEADER.size:at + TRIAL.HEADER.size + len(payload)] = payload
        self.backup = bytes(top)
        self.path.write_bytes(self.backup)
        self.digest = hashlib.sha256(self.backup).hexdigest()
        self.args.backup_sha256 = self.digest
        self.args.execute_stale_trial = True
        with self.assertRaisesRegex(ValueError, "device-bound"):
            ENTRY.stale_trial(self.args, backend_factory=lambda *_, **__: self.fail("ROM opened"),
                              prompt=lambda _: "GCU-R4K")
        IDENTITY.create_receipt(self.path, self.digest, "1020304050607080")
        prompts = []

        def ask(message):
            prompts.append(message)
            return ("GCU-R4K" if len(prompts) == 1 else
                    "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR")

        backend = FakeBackend(self.backup, ask)
        result = ENTRY.stale_trial(self.args,
                                   backend_factory=lambda *_, **__: backend, prompt=ask)
        self.assertEqual(result["verified_sha256"], self.digest)
        self.assertEqual(backend.current, self.backup)
        self.assertEqual(len([call for call in backend.calls if isinstance(call, tuple)
                              and call[0] == "write"]), 2)
        self.assertEqual(len(prompts), 2)

    def test_stale_trial_rejects_wrong_flash_id_before_consent(self):
        IDENTITY.create_receipt(self.path, self.digest, "1020304050607080")
        self.args.execute_stale_trial = True
        wrong = FakeBackend(self.backup, lambda _: self.fail("Write consent requested"),
                            flash_id="1020304050607081")
        with self.assertRaisesRegex(ValueError, "different flash device"):
            ENTRY.stale_trial(self.args, backend_factory=lambda *_, **__: wrong,
                              prompt=lambda _: "GCU-R4K")
        self.assertEqual(wrong.calls, ["rom", "id"])


if __name__ == "__main__":
    unittest.main()
