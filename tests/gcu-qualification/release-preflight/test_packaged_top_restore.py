"""Optional exact-package restore trial with synthetic private data and fake ROM.

Set GCU_INSTALLER_PACKAGE to an ignored owner-local installer package. The
default public suite skips this test because no private package is shipped.
"""

import argparse
import hashlib
import importlib.util
import os
from pathlib import Path
import struct
import sys
import tempfile
import unittest
import zlib


class FakeRom:
    def __init__(self, contents, *, interrupt=False, ask=None):
        self.contents = bytearray(contents)
        self.interrupt = interrupt
        self.ask = ask
        self.calls = []
        self.flash_id = "1020304050607080"
        self.expected_flash_id = None

    def verify_rom(self):
        self.calls.append("rom")

    def read_flash_id(self):
        self.calls.append("id")
        return self.flash_id

    def require_flash_id(self, expected):
        self.expected_flash_id = expected

    def read_top(self):
        self.calls.append("top")
        return bytes(self.contents)

    def confirm_top_write(self, changed):
        self.calls.append(("consent", tuple(changed)))
        phrase = "RESTORE GCU-R4K PRIVATE TOP"
        if self.ask("Type " + phrase + ": ") != phrase:
            raise ValueError("Owner canceled")

    def confirm_stale_trial_pair(self, sector, trial, original):
        self.calls.append(("trial-consent", sector))
        phrase = "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR"
        if self.ask("Type " + phrase + ": ") != phrase:
            raise ValueError("Owner canceled")

    def cancel_write(self):
        self.calls.append("cancel")

    def write_sector(self, offset, data):
        index = (offset - 0xF0000) // 4096
        self.calls.append(("write", index))
        if self.interrupt:
            self.contents[index * 4096] = data[0]
            raise KeyboardInterrupt("synthetic power loss")
        self.contents[index * 4096:(index + 1) * 4096] = data

    def read_sector(self, offset):
        index = (offset - 0xF0000) // 4096
        self.calls.append(("read", index))
        return bytes(self.contents[index * 4096:(index + 1) * 4096])


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


class PackagedTopRestoreTests(unittest.TestCase):
    def test_exact_package_stale_sector_trial_restores_all_bytes(self):
        selected = os.environ.get("GCU_INSTALLER_PACKAGE")
        if not selected:
            self.skipTest("Set GCU_INSTALLER_PACKAGE for exact owner-local package qualification")
        package = Path(selected).resolve(strict=True)
        root = Path(__file__).resolve().parents[3]
        self.assertEqual(package.parent, root / "GCU-R4K-Local")
        tool = package / "tools/gcu-private-sector-trial.py"
        digest, relative = next((line.split("  ", 1) for line in
                                 (package / "SHA256SUMS").read_text().splitlines()
                                 if line.endswith("  tools/gcu-private-sector-trial.py")))
        self.assertEqual(relative, "tools/gcu-private-sector-trial.py")
        self.assertEqual(hashlib.sha256(tool.read_bytes()).hexdigest(), digest)
        trial = load("gcu_exact_stale_trial", tool)
        top = bytearray([0xFF] * trial.TOP_SIZE)
        for sector, record_id in enumerate([0] * 4 + [1] * 4 + [2, 3, 4, 6]):
            payload = bytes((record_id, sector))
            start = sector * trial.SECTOR_SIZE
            top[start:start + trial.HEADER.size] = trial.HEADER.pack(
                trial.MAGIC, record_id, 0, sector + 1, len(payload), zlib.crc32(payload))
            top[start + trial.HEADER.size:start + trial.HEADER.size + len(payload)] = payload
        backup = bytes(top)
        rom = FakeRom(backup, ask=lambda _: "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR")
        result = trial.exercise_stale_sector_trial(
            backup, hashlib.sha256(backup).hexdigest(), rom)
        self.assertEqual(result["sector_restored"], 0)
        self.assertEqual(bytes(rom.contents), backup)
        self.assertEqual(len([call for call in rom.calls if isinstance(call, tuple) and
                              call[0] == "write"]), 2)

    def test_exact_package_recovers_interrupted_private_host_restore(self):
        selected = os.environ.get("GCU_INSTALLER_PACKAGE")
        if not selected:
            self.skipTest("Set GCU_INSTALLER_PACKAGE for exact owner-local package qualification")
        package = Path(selected).resolve(strict=True)
        root = Path(__file__).resolve().parents[3]
        self.assertEqual(package.parent, root / "GCU-R4K-Local")
        entries = (package / "SHA256SUMS").read_text(encoding="ascii").splitlines()
        self.assertGreaterEqual(len(entries), 3)
        paths = set()
        for line in entries:
            digest, relative = line.split("  ", 1)
            self.assertNotIn(relative, paths)
            paths.add(relative)
            path = package / relative
            self.assertFalse(path.is_symlink())
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), digest)
        tools = package / "tools"
        entry = load("gcu_packaged_top_restore", tools / "gcu-top-restore-experimental.py")
        identity = load("gcu_packaged_top_identity", tools / "gcu-top-backup-identity.py")
        inspect = load("gcu_packaged_host_inspect", tools / "gcu-host-record-inspect.py")

        # Fabricated addresses and keys; no owner data enters the test.
        payload = bytearray(inspect.HOST_LENGTH)
        struct.pack_into("<IHBB", payload, 0, inspect.HOST_MAGIC, 1, 2, 1)
        for index in range(2):
            at = 8 + 28 * index
            payload[at:at + 6] = bytes([index + 1] * 6)
            payload[at + 6:at + 22] = bytes([index + 3] * 16)
            payload[at + 22:at + 28] = bytes([2, 2, index, index, 1, 0])
        record = inspect.HEADER.pack(inspect.MAGIC, inspect.HOST_ID, 0, 7,
                                     len(payload), zlib.crc32(payload)) + payload
        original = bytearray([0xFF] * 0x10000)
        original[3 * 4096:3 * 4096 + len(record)] = record
        original = bytes(original)
        self.assertEqual(inspect.inspect_pool(original)["host_count"], 2)
        digest = hashlib.sha256(original).hexdigest()
        with tempfile.TemporaryDirectory(prefix="gcu-packaged-restore-") as temp:
            backup = Path(temp) / "private-top.bin"
            backup.write_bytes(original)
            backup.chmod(0o600)
            sidecar = Path(str(backup) + ".sha256")
            sidecar.write_text(digest + "\n", encoding="ascii")
            sidecar.chmod(0o600)
            identity.create_receipt(backup, digest, "1020304050607080")
            args = argparse.Namespace(backup=backup, backup_sha256=None,
                                      picotool="unused", picotool_sha256="a" * 64,
                                      libusb="unused", libusb_sha256="b" * 64,
                                      bus=1, ports=[2, 3], volume="unused",
                                      execute_private_restore=True)
            prompts = []
            def ask(message):
                prompts.append(message)
                return ("GCU-R4K" if message.startswith("Confirm this board")
                        else "RESTORE GCU-R4K PRIVATE TOP")
            failed = FakeRom(bytes([0xFF] * 0x10000), interrupt=True, ask=ask)
            with self.assertRaisesRegex(Exception, "sector-3: synthetic power loss"):
                entry.restore(args, backend_factory=lambda *_, **__: failed,
                              prompt=ask)
            self.assertEqual(inspect.inspect_pool(failed.contents)["host_record"], "absent")
            resumed = FakeRom(failed.contents, ask=ask)
            result = entry.restore(args, backend_factory=lambda *_, **__: resumed,
                                   prompt=ask)
            self.assertEqual(result, {"sectors_restored": 1, "verified_sha256": digest})
            self.assertEqual(bytes(resumed.contents), original)
            self.assertEqual(inspect.inspect_pool(resumed.contents)["host_count"], 2)
            self.assertEqual([call for call in failed.calls if isinstance(call, tuple)],
                             [("consent", (3,)), ("read", 3), ("write", 3)])
            self.assertIn(("consent", (3,)), resumed.calls)
            self.assertEqual(len(prompts), 4)


if __name__ == "__main__":
    unittest.main()
