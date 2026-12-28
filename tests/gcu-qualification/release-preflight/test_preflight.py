"""Failure cases for the read-only compatibility manifest verifier."""

import copy
import hashlib
import importlib.util
from pathlib import Path
import struct
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-release-preflight.py"
SPEC = importlib.util.spec_from_file_location("gcu_release_preflight", SOURCE)
PREFLIGHT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PREFLIGHT)


class PreflightTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.images = []
        for name in ("controller.uf2", "boot.bin", "partition.bin", "application.bin"):
            path = self.root / name
            path.write_bytes(name.encode())
            self.images.append({"path": name, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
        self.pair = {
            "name": "fixture",
            "rp2040": {"version": 123, "image": self.images[0]},
            "esp32": {"version": "0xB005", "segments": [
                {"offset": offset, "image": image}
                for offset, image in zip(PREFLIGHT.ESP_OFFSETS, self.images[1:])
            ]},
        }

    def verify(self, pair):
        PREFLIGHT.verify_pair(self.root, pair, lambda _: (0x10000000, 0x10000100))

    def test_valid_pair(self):
        self.verify(self.pair)

    def test_closed_case_pair_requires_complete_checked_binary_and_hashes(self):
        pair = copy.deepcopy(self.pair)
        pair["rp2040"]["app_binary"] = {"path": "rp-app.bin", "sha256": "0" * 64}
        with self.assertRaisesRegex(ValueError, "RP2040 identity"):
            self.verify(pair)
        pair["rp2040"].update(installed_bootloader_sha256="a" * 64,
                              reviewed_embedded_bootloader_sha256="b" * 64)
        binary = self.root / "rp-app.bin"
        binary.write_bytes(b"B" * (0x8000 + 256))
        pair["rp2040"]["app_binary"]["sha256"] = hashlib.sha256(binary.read_bytes()).hexdigest()
        chunks = []
        data = binary.read_bytes()
        for index in range(len(data) // 256):
            block = bytearray(512)
            struct.pack_into("<8I", block, 0, 0x0A324655, 0x9E5D5157, 0x2000,
                             0x10000000 + index * 256, 256, index,
                             len(data) // 256, 0xE48BFF56)
            block[32:288] = data[index * 256:(index + 1) * 256]
            struct.pack_into("<I", block, 508, 0x0AB16F30)
            chunks.append(block)
        uf2 = self.root / "controller.uf2"
        uf2.write_bytes(b"".join(chunks))
        pair["rp2040"]["image"]["sha256"] = hashlib.sha256(uf2.read_bytes()).hexdigest()
        boot_hash = hashlib.sha256(data[:0x8000]).hexdigest()
        pair["rp2040"]["reviewed_embedded_bootloader_sha256"] = boot_hash
        pair["rp2040"]["installed_bootloader_sha256"] = boot_hash
        self.verify(pair)
        pair["rp2040"]["reviewed_embedded_bootloader_sha256"] = "wrong"
        with self.assertRaisesRegex(ValueError, "compatibility hashes"):
            self.verify(pair)
        pair["rp2040"]["reviewed_embedded_bootloader_sha256"] = "b" * 64
        with self.assertRaisesRegex(ValueError, "reviewed target hash"):
            self.verify(pair)
        pair["rp2040"]["reviewed_embedded_bootloader_sha256"] = boot_hash
        binary.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "integrity"):
            self.verify(pair)

    def test_explicit_record_capacity_matches_optional_features(self):
        pair = copy.deepcopy(self.pair)
        pair["optional_records"] = ["turbo-v1", "sequence-v1"]
        pair["record_id_count"] = 9
        with self.assertRaisesRegex(ValueError, "Record ID capacity"):
            self.verify(pair)
        pair["record_id_count"] = 11
        self.verify(pair)
        pair["record_id_count"] = True
        with self.assertRaisesRegex(ValueError, "Record ID capacity"):
            self.verify(pair)

    def test_optional_record_declaration_is_strict(self):
        pair = copy.deepcopy(self.pair)
        pair["optional_records"] = ["rgb-v1", "turbo-v1", "sequence-v1"]
        self.verify(pair)
        pair["optional_records"] = ["hosts-v1", "rgb-v1", "turbo-v1", "sequence-v1"]
        self.verify(pair)
        pair["optional_records"] = ["rgb-v2", "turbo-v1", "sequence-v1"]
        self.verify(pair)
        for invalid in (["turbo-v1", "rgb-v1"], ["rgb-v1", "rgb-v1"],
                        ["rgb-v1", "rgb-v2"],
                        ["sequence-v1", "turbo-v1"], ["rgb-v1", "hosts-v1"],
                        ["future-v2"], "rgb-v1"):
            pair["optional_records"] = invalid
            with self.subTest(invalid=invalid), self.assertRaisesRegex(ValueError, "optional record"):
                self.verify(pair)

    def test_future_pair_cannot_silently_omit_optional_records(self):
        pair = copy.deepcopy(self.pair)
        with self.assertRaisesRegex(ValueError, "optional_records"):
            PREFLIGHT.require_optional_declarations([pair])
        pair["optional_records"] = []
        PREFLIGHT.require_optional_declarations([pair])
        pair.pop("optional_records")
        name, identity = next(iter(PREFLIGHT.LEGACY_IMAGES_WITHOUT_OPTIONAL_RECORDS.items()))
        pair["name"] = name
        pair["rp2040"]["version"] = identity[0]
        pair["esp32"]["version"] = identity[1]
        pair["rp2040"]["image"]["sha256"] = identity[2]
        for item, digest in zip(pair["esp32"]["segments"], identity[3]):
            item["image"]["sha256"] = digest
        PREFLIGHT.require_optional_declarations([pair])
        pair["rp2040"]["image"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "optional_records"):
            PREFLIGHT.require_optional_declarations([pair])

    def test_bad_digest(self):
        pair = copy.deepcopy(self.pair)
        pair["rp2040"]["image"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "integrity"):
            self.verify(pair)

    def test_bad_flash_offset(self):
        pair = copy.deepcopy(self.pair)
        pair["esp32"]["segments"][1]["offset"] = 0x9000
        with self.assertRaisesRegex(ValueError, "offset"):
            self.verify(pair)

    def test_unsafe_path_and_symlink(self):
        with self.assertRaises(ValueError):
            PREFLIGHT.safe_path(self.root, "../outside")
        (self.root / "link.uf2").symlink_to(self.root / "controller.uf2")
        with self.assertRaisesRegex(ValueError, "Symlink"):
            PREFLIGHT.verified_file(self.root, {
                "path": "link.uf2", "sha256": self.images[0]["sha256"]})

    def test_mismatched_version_and_span(self):
        pair = copy.deepcopy(self.pair)
        pair["esp32"]["version"] = "unknown"
        with self.assertRaisesRegex(ValueError, "identity"):
            self.verify(pair)
        with self.assertRaisesRegex(ValueError, "application range"):
            PREFLIGHT.verify_pair(self.root, self.pair,
                                  lambda _: (0x10000000, 0x10100000))

    def test_overlapping_radio_image(self):
        (self.root / "boot.bin").write_bytes(b"x" * 0x7001)
        pair = copy.deepcopy(self.pair)
        pair["esp32"]["segments"][0]["image"]["sha256"] = hashlib.sha256(
            (self.root / "boot.bin").read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError, "flash bounds"):
            self.verify(pair)

    def test_recovery_verifier_checked_before_import(self):
        tools = self.root / "tools"
        tools.mkdir()
        verifier = tools / "recover.py"
        marker = self.root / "executed"
        verifier.write_text(f"from pathlib import Path\nPath({str(marker)!r}).touch()\n")
        original = hashlib.sha256(verifier.read_bytes()).hexdigest()
        (self.root / "SHA256SUMS").write_text(f"{original}  tools/recover.py\n")
        verifier.write_text(verifier.read_text() + "# modified after manifest\n")
        with self.assertRaisesRegex(ValueError, "integrity"):
            PREFLIGHT.recovery_module(self.root)
        self.assertFalse(marker.exists())

        (self.root / "SHA256SUMS").write_text(
            f"{hashlib.sha256(verifier.read_bytes()).hexdigest()}  tools/recover.py\n")
        PREFLIGHT.recovery_module(self.root)
        self.assertTrue(marker.exists())


if __name__ == "__main__":
    unittest.main()
