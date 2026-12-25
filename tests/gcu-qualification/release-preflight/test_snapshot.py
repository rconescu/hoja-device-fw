"""Private backup integrity and interrupted-write behavior, without a controller."""

import importlib.util
import json
from pathlib import Path
import tempfile
import types
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-config-snapshot.py"
SPEC = importlib.util.spec_from_file_location("gcu_config_snapshot", SOURCE)
SNAPSHOT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SNAPSHOT)


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.parent = Path(self.temp.name)
        self.sizes = (64, 256, 1024, 256, 64, 32, 8, 64, 2048)
        self.blocks = [bytes([index + 1]) * size for index, size in enumerate(self.sizes)]

    def test_complete_private_snapshot(self):
        output = self.parent / "owner-only"
        SNAPSHOT.write_private_snapshot(output, self.blocks, 1798120004, 0xB005, self.sizes)
        record = SNAPSHOT.verify_private_snapshot(output, self.sizes)
        self.assertEqual((record["rp2040"], record["esp32"]), (1798120004, 0xB005))
        self.assertEqual(output.stat().st_mode & 0o077, 0)
        self.assertTrue(all((output / f"block-{index}.bin").stat().st_mode & 0o077 == 0
                            for index in range(9)))
        with self.assertRaisesRegex(ValueError, "new snapshot name"):
            SNAPSHOT.write_private_snapshot(output, self.blocks, 1, 2, self.sizes)
        (output / "block-2.bin").write_bytes(b"bad")
        with self.assertRaisesRegex(ValueError, "integrity"):
            SNAPSHOT.verify_private_snapshot(output, self.sizes)

    def test_rejects_partial_or_misplaced_backup(self):
        with self.assertRaisesRegex(ValueError, "count or size"):
            SNAPSHOT.write_private_snapshot(self.parent / "partial", self.blocks[:-1], 1, 2, self.sizes)
        self.assertFalse((self.parent / "partial").exists())
        output = self.parent / "owner-only"
        SNAPSHOT.write_private_snapshot(output, self.blocks, 1, 2, self.sizes)
        manifest = json.loads((output / "manifest.json").read_text())
        manifest["sizes"][0] = 8
        (output / "manifest.json").write_text(json.dumps(manifest))
        with self.assertRaisesRegex(ValueError, "manifest"):
            SNAPSHOT.verify_private_snapshot(output, self.sizes)

    def test_interrupted_local_backup_never_publishes_partial_destination(self):
        output = self.parent / "interrupted"
        with patch.object(SNAPSHOT.os, "fsync", side_effect=OSError("simulated disk loss")):
            with self.assertRaisesRegex(OSError, "disk loss"):
                SNAPSHOT.write_private_snapshot(output, self.blocks, 1, 2, self.sizes)
        self.assertFalse(output.exists())
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_private_output_policy_rejects_public_checkout(self):
        checkout = self.parent / "checkout"
        package = checkout / "GCU-R4K-Local"
        checkout.mkdir()
        package.mkdir()
        self.assertFalse(SNAPSHOT.private_destination_allowed(checkout / "backup", package, checkout))
        self.assertTrue(SNAPSHOT.private_destination_allowed(package / "backup", package, checkout))
        self.assertTrue(SNAPSHOT.private_destination_allowed(self.parent / "external", package, checkout))
        self.assertFalse(SNAPSHOT.private_destination_allowed(checkout / "backup", checkout, checkout))
        self.assertTrue(SNAPSHOT.private_destination_allowed(package / "backup", package, None))


class DeviceReadTests(unittest.TestCase):
    def test_stock_and_bridge_metadata_layouts(self):
        preflight = SNAPSHOT.preflight_module()
        cases = ((1752900969, "0xA02C", b"GCU-R4K", 5, 0),
                 (1798120004, "0xB005", b"GCU 1", 63, 25))
        for version, radio, name, radio_size, radio_offset in cases:
            with self.subTest(version=version):
                identity = bytearray(802)
                identity[:len(name)] = name
                identity[704:708] = version.to_bytes(4, "little")
                radio_data = bytearray(radio_size)
                radio_data[radio_offset:radio_offset + 2] = int(radio, 16).to_bytes(2, "little")
                calls = []

                class FakeUSB:
                    def __init__(self, names):
                        self.names = names

                    def __enter__(self):
                        self_outer.assertEqual(self.names, (name.decode(),))
                        return self

                    def __exit__(self, *_):
                        pass

                def fake_read(_pad, report, block, size=None):
                    calls.append((report, block, size))
                    if report == 3 and block == 0:
                        return bytes(identity)
                    if report == 3 and block == 6:
                        return bytes(radio_data)
                    return bytes([block]) * size

                self_outer = self
                calibration = types.SimpleNamespace(READ_CONFIG=1, READ_STATIC=3,
                    StockUSB=FakeUSB, read_block=fake_read)
                manifest = {"recovery": {"directory": "tests"},
                            "pairs": [{"name": "source", "rp2040": {"version": version},
                                       "esp32": {"version": radio}}]}
                with patch.dict("sys.modules", {"calibration": calibration}):
                    found_version, found_radio, blocks = preflight.read_device_snapshot(
                        Path("."), manifest, "source")
                self.assertEqual((found_version, found_radio), (version, int(radio, 16)))
                self.assertEqual(len(blocks), 9)
                self.assertEqual(calls[1], (3, 6, radio_size))

    def test_stock_radio_query_retries_once_after_rom(self):
        preflight = SNAPSHOT.preflight_module()
        identity = bytearray(802)
        identity[:7] = b"GCU-R4K"
        identity[704:708] = (1752900969).to_bytes(4, "little")
        reads = 0

        class FakeUSB:
            def __init__(self, names):
                assert names == ("GCU-R4K",)

            def __enter__(self):
                return self

            def __exit__(self, *_):
                pass

        def fake_read(_pad, report, block, size=None):
            nonlocal reads
            if report == 3 and block == 0:
                return bytes(identity)
            if report == 3 and block == 6:
                reads += 1
                return b"\0" * 5 if reads == 1 else b"\x2c\xa0\0\0\0"
            return bytes([block]) * size

        calibration = types.SimpleNamespace(READ_CONFIG=1, READ_STATIC=3,
            StockUSB=FakeUSB, read_block=fake_read)
        manifest = {"recovery": {"directory": "tests"}, "pairs": [{"name": "stock",
            "rp2040": {"version": 1752900969}, "esp32": {"version": "0xA02C"}}]}
        with patch.dict("sys.modules", {"calibration": calibration}), \
             patch.object(preflight.time, "sleep"):
            _, radio, _ = preflight.read_device_snapshot(Path("."), manifest, "stock")
        self.assertEqual((radio, reads), (0xA02C, 2))


if __name__ == "__main__":
    unittest.main()
