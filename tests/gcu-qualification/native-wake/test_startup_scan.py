"""Synthetic private inputs for the passive wake scanner's fail-closed preflight."""

import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import sys


SCRIPT = Path(__file__).resolve().parents[3] / "scripts/gcu-wake-startup-scan.py"
spec = importlib.util.spec_from_file_location("gcu_wake_startup_scan", SCRIPT)
scanner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scanner)


class StartupScanInputs(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.snapshot = self.root / "snapshot"
        self.snapshot.mkdir(mode=0o700)
        self.bond = self.root / "bond.bin"
        config = bytearray(64)
        config[0] = 0x14
        config[2:8] = bytes((1, 2, 3, 4, 5, 6))
        config[24:30] = bytes((10, 11, 12, 13, 14, 15))
        self.config = bytes(config)
        self.write(self.snapshot / "block-0.bin", self.config)
        other_blocks = [bytes(size) for size in scanner.EXPECTED_SIZES[1:]]
        for index, block in enumerate(other_blocks, 1):
            self.write(self.snapshot / f"block-{index}.bin", block)
        manifest = {"schema": 1, "rp2040": 1798120004, "esp32": 0xB005,
                    "sizes": list(scanner.EXPECTED_SIZES),
                    "sha256": [hashlib.sha256(block).hexdigest()
                               for block in [self.config, *other_blocks]]}
        self.write(self.snapshot / "manifest.json", (json.dumps(manifest) + "\n").encode())
        self.write(self.bond, bytes((1, 2, 3, 4, 5, 8, 10, 11, 12, 13, 14, 15)) + bytes(range(16)))

    @staticmethod
    def write(path, data):
        path.write_bytes(data)
        path.chmod(0o600)

    def test_matching_private_reference(self):
        self.assertEqual(scanner.checked_host(self.snapshot, self.bond),
                         bytes((10, 11, 12, 13, 14, 15)))

    def test_installed_hotfix_reference(self):
        path = self.snapshot / "manifest.json"
        manifest = json.loads(path.read_text())
        manifest["rp2040"] = 1798360005
        self.write(path, json.dumps(manifest).encode())
        self.assertEqual(scanner.checked_host(self.snapshot, self.bond),
                         bytes((10, 11, 12, 13, 14, 15)))

    def test_wrong_host_fails(self):
        changed = bytearray(self.bond.read_bytes())
        changed[6] ^= 1
        self.write(self.bond, changed)
        with self.assertRaises(ValueError):
            scanner.checked_host(self.snapshot, self.bond)

    def test_checksum_fails(self):
        changed = bytearray(self.config)
        changed[24] ^= 1
        self.write(self.snapshot / "block-0.bin", changed)
        with self.assertRaises(ValueError):
            scanner.checked_host(self.snapshot, self.bond)

    def test_public_or_linked_bond_fails(self):
        self.bond.chmod(0o644)
        with self.assertRaises(ValueError):
            scanner.checked_host(self.snapshot, self.bond)
        self.bond.chmod(0o600)
        link = self.root / "bond-link.bin"
        link.symlink_to(self.bond)
        with self.assertRaises(ValueError):
            scanner.checked_host(self.snapshot, link)

    def test_wrong_firmware_fails(self):
        path = self.snapshot / "manifest.json"
        manifest = json.loads(path.read_text())
        manifest["rp2040"] = 1798120003
        self.write(path, json.dumps(manifest).encode())
        with self.assertRaises(ValueError):
            scanner.checked_host(self.snapshot, self.bond)

    def test_scan_passes_only_private_path_to_signed_app(self):
        app = self.root / "GC Ultimate BLE Check.app"
        executable = app / "Contents/MacOS/GC Ultimate BLE Check"
        executable.parent.mkdir(parents=True)
        executable.write_bytes(b"test")
        argv = ["gcu-wake-startup-scan.py", "--snapshot", str(self.snapshot),
                "--bond", str(self.bond), "--app", str(app), "--scan"]
        with patch.object(sys, "argv", argv), patch.object(scanner.subprocess, "run") as run:
            run.return_value.returncode = 0
            self.assertEqual(scanner.main(), 0)
        self.assertEqual(run.call_count, 2)
        self.assertEqual(run.call_args.args[0][1:],
                         ["--native-wake-scan-file", str(self.bond)])
        self.assertNotIn(bytes((10, 11, 12, 13, 14, 15)).hex(), str(run.call_args))


if __name__ == "__main__":
    unittest.main()
