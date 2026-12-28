"""Closed-case application extraction rejects unsafe or incomplete UF2 images."""

import importlib.util
import copy
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-uf2-app.py"
SPEC = importlib.util.spec_from_file_location("gcu_uf2_app", SOURCE)
UF2 = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(UF2)
PREFLIGHT_SPEC = importlib.util.spec_from_file_location(
    "gcu_uf2_preflight", SOURCE.with_name("gcu-release-preflight.py"))
PREFLIGHT = importlib.util.module_from_spec(PREFLIGHT_SPEC)
PREFLIGHT_SPEC.loader.exec_module(PREFLIGHT)


def image_for(raw):
    assert len(raw) % UF2.UF2_PAYLOAD_SIZE == 0
    total = len(raw) // UF2.UF2_PAYLOAD_SIZE
    blocks = []
    for index in range(total):
        block = bytearray(UF2.UF2_BLOCK_SIZE)
        struct.pack_into("<8I", block, 0, *UF2.UF2_START, 0x2000,
                         UF2.FLASH_BASE + index * UF2.UF2_PAYLOAD_SIZE,
                         UF2.UF2_PAYLOAD_SIZE, index, total, UF2.UF2_FAMILY_RP2040)
        block[32:288] = raw[index * 256:(index + 1) * 256]
        struct.pack_into("<I", block, 508, UF2.UF2_END)
        blocks.append(bytes(block))
    return b"".join(blocks)


class UF2AppTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.boot = b"B" * UF2.BOOT_SIZE
        cls.app = b"A" * 512
        cls.binary = cls.boot + cls.app
        cls.image = image_for(cls.binary)

    def test_extracts_only_application(self):
        self.assertEqual(UF2.application_from_uf2(
            self.image, self.boot, exact_binary=self.binary), self.app)

    def test_rejects_bootloader_change_or_no_application(self):
        with self.assertRaisesRegex(ValueError, "without a reviewed"):
            UF2.application_from_uf2(self.image, b"C" * UF2.BOOT_SIZE,
                                     exact_binary=self.binary)
        with self.assertRaisesRegex(ValueError, "reviewed target hash"):
            UF2.application_from_uf2(self.image, b"C" * UF2.BOOT_SIZE,
                                     exact_binary=self.binary,
                                     reviewed_target_bootloader_sha256="0" * 64)
        self.assertEqual(UF2.application_from_uf2(
            self.image, b"C" * UF2.BOOT_SIZE,
            exact_binary=self.binary,
            reviewed_target_bootloader_sha256=hashlib.sha256(self.boot).hexdigest()), self.app)
        with self.assertRaisesRegex(ValueError, "no RP2040 application"):
            UF2.application_from_uf2(image_for(self.boot), self.boot,
                                     exact_binary=self.boot)

    def test_rejects_bin_mismatch_or_nonzero_uf2_padding(self):
        with self.assertRaisesRegex(ValueError, "Exact BIN differs"):
            UF2.application_from_uf2(self.image, self.boot,
                                     exact_binary=self.binary[:-1])
        padded = image_for(self.binary + b"\0" * 256)
        with self.assertRaisesRegex(ValueError, "Exact BIN differs"):
            UF2.application_from_uf2(padded, self.boot,
                                     exact_binary=self.binary[:-1])
        self.assertEqual(UF2.application_from_uf2(
            padded, self.boot, exact_binary=self.binary), self.app)

    def test_rejects_gaps_reordered_blocks_and_wrong_family(self):
        for offset, value in ((UF2.UF2_BLOCK_SIZE + 12, UF2.FLASH_BASE + 512),
                              (UF2.UF2_BLOCK_SIZE + 20, 0),
                              (UF2.UF2_BLOCK_SIZE + 28, 0)):
            with self.subTest(offset=offset):
                damaged = bytearray(self.image)
                struct.pack_into("<I", damaged, offset, value)
                with self.assertRaisesRegex(ValueError, "UF2 layout"):
                    UF2.application_from_uf2(bytes(damaged), self.boot,
                                             exact_binary=self.binary)

    def test_rejects_truncated_and_out_of_bounds_images(self):
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            UF2.application_from_uf2(self.image[:-1], self.boot,
                                     exact_binary=self.binary)
        oversized = image_for(self.boot + b"A" * (UF2.STAGE_OFFSET - UF2.BOOT_SIZE + 256))
        with self.assertRaisesRegex(ValueError, "UF2 layout"):
            UF2.application_from_uf2(oversized, self.boot,
                                     exact_binary=self.binary)

    def test_reviewed_owner_local_hotfixes_use_pinned_app_only_image(self):
        root = SOURCE.parents[1]
        local = root / "GCU-R4K-Local"
        manifest_path = local / "GCU-R4K-Enhancement-Installed-Hotfix-1798360005/compatibility.json"
        if not manifest_path.is_file():
            self.skipTest("Owner-local reviewed image set is unavailable")
        manifest = json.loads(manifest_path.read_text())
        source = next(pair for pair in manifest["pairs"]
                      if pair["name"] == "installed-1798120004-b005")
        image = (local / source["rp2040"]["image"]["path"]).read_bytes()
        raw = b"".join(image[index + 32:index + 288]
                       for index in range(0, len(image), UF2.UF2_BLOCK_SIZE))
        boot = raw[:UF2.BOOT_SIZE]
        self.assertEqual(hashlib.sha256(boot).hexdigest(),
                         "ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48")
        for directory in ("GCU-R4K-Installed-Hotfix-1798360005",
                          "GCU-R4K-Wake-Repair-1798360006"):
            with self.subTest(directory=directory):
                candidate = local / directory
                metadata = json.loads((candidate / "candidate.json").read_text())
                uf2 = (candidate / "gcu_r4k.uf2").read_bytes()
                binary = (candidate / "gcu_r4k.bin").read_bytes()
                self.assertEqual(hashlib.sha256(uf2).hexdigest(), metadata["rp2040_uf2_sha256"])
                self.assertEqual(hashlib.sha256(binary).hexdigest(), metadata["rp2040_bin_sha256"])
                self.assertEqual(UF2.application_from_uf2(
                    uf2, boot, exact_binary=binary,
                    reviewed_target_bootloader_sha256=
                    "4a0cdb7fb5b0957255ba3cd46b65d9f6d1094698bbd01245c5f9e55ebed98847"),
                    binary[UF2.BOOT_SIZE:])
                if directory.endswith("0005"):
                    pair = copy.deepcopy(next(item for item in manifest["pairs"]
                                              if item["name"] ==
                                              "experimental-installed-hotfix-1798360005-b005"))
                    pair["rp2040"].update(
                        app_binary={"path": str((candidate / "gcu_r4k.bin").relative_to(local)),
                                    "sha256": metadata["rp2040_bin_sha256"]},
                        installed_bootloader_sha256=hashlib.sha256(boot).hexdigest(),
                        reviewed_embedded_bootloader_sha256=
                        "4a0cdb7fb5b0957255ba3cd46b65d9f6d1094698bbd01245c5f9e55ebed98847")
                    PREFLIGHT.verify_pair(
                        local, pair,
                        lambda _: (UF2.FLASH_BASE, UF2.FLASH_BASE + len(binary)))
                    self.assertEqual(PREFLIGHT.verified_closed_case_application(
                        local, pair, boot), binary[UF2.BOOT_SIZE:])

    def test_manifest_gate_binds_exact_images_to_installed_bootloader(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "target.uf2").write_bytes(self.image)
            (root / "target.bin").write_bytes(self.binary)
            rp = {
                "version": 1,
                "image": {"path": "target.uf2", "sha256": hashlib.sha256(self.image).hexdigest()},
                "app_binary": {"path": "target.bin",
                               "sha256": hashlib.sha256(self.binary).hexdigest()},
                "installed_bootloader_sha256": hashlib.sha256(self.boot).hexdigest(),
                "reviewed_embedded_bootloader_sha256": hashlib.sha256(self.boot).hexdigest(),
            }
            pair = {"rp2040": rp}
            self.assertEqual(PREFLIGHT.verified_closed_case_application(root, pair, self.boot),
                             self.app)
            with self.assertRaisesRegex(ValueError, "Live bootloader differs"):
                PREFLIGHT.verified_closed_case_application(root, pair,
                                                           b"C" * UF2.BOOT_SIZE)
            rp["reviewed_embedded_bootloader_sha256"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "reviewed target hash"):
                PREFLIGHT.verified_closed_case_application(root, pair, self.boot)
            rp["reviewed_embedded_bootloader_sha256"] = hashlib.sha256(self.boot).hexdigest()
            (root / "target.bin").write_bytes(self.binary[:-1])
            with self.assertRaisesRegex(ValueError, "integrity"):
                PREFLIGHT.verified_closed_case_application(root, pair, self.boot)


if __name__ == "__main__":
    unittest.main()
