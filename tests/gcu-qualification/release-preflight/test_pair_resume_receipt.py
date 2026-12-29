"""Fail-closed private receipt checks for a closed-case interrupted app write."""

import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location(
    "gcu_pair_resume_receipt", ROOT / "scripts/gcu-pair-resume-receipt.py")
RECEIPT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RECEIPT)


class ReceiptTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.private = Path(self.temp.name) / "private"
        self.private.mkdir(mode=0o700)
        self.boot = b"B" * 0x8000
        self.top = b"P" * 0x10000
        self.app = b"A" * 4096
        self.manifest = b'{"schema":1}'
        self.top_file = self.private / RECEIPT.TOP_NAME
        self.top_file.write_bytes(self.top)
        self.top_file.chmod(0o600)
        self.args = (self.private, "source", "target", (1, (2, 3)),
                     self.manifest, self.app, self.boot, self.top)

    def test_create_verify_and_no_replace(self):
        path = RECEIPT.create(*self.args)
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        self.assertEqual(RECEIPT.topology_for(self.private, "source", "target",
                                               self.manifest), (1, (2, 3)))
        self.assertEqual(RECEIPT.verify(*self.args)["app_sha256"],
                         hashlib.sha256(self.app).hexdigest())
        with self.assertRaises(FileExistsError):
            RECEIPT.create(*self.args)

    def test_mismatch_rejected_before_any_write(self):
        RECEIPT.create(*self.args)
        changes = {1: "other-source", 2: "other-target", 3: (1, (9,)),
                   4: b'{"schema":2}', 5: b"C" * 4096,
                   6: b"C" * 0x8000, 7: b"C" * 0x10000}
        for index, value in changes.items():
            with self.subTest(index=index):
                args = list(self.args)
                args[index] = value
                with self.assertRaises(ValueError):
                    RECEIPT.verify(*args)

    def test_private_files_and_top_backup_required(self):
        path = RECEIPT.create(*self.args)
        path.chmod(0o644)
        with self.assertRaises(ValueError):
            RECEIPT.verify(*self.args)
        path.chmod(0o600)
        self.top_file.write_bytes(b"changed" + self.top[7:])
        with self.assertRaises(ValueError):
            RECEIPT.verify(*self.args)
        self.top_file.write_bytes(self.top)
        self.top_file.unlink()
        self.top_file.symlink_to(Path(self.temp.name) / "other-top")
        with self.assertRaises(ValueError):
            RECEIPT.verify(*self.args)

    def test_receipt_tampering_and_shared_directory_rejected(self):
        path = RECEIPT.create(*self.args)
        data = json.loads(path.read_text())
        data["usb_ports"] = [2, 4]
        path.write_text(json.dumps(data))
        with self.assertRaises(ValueError):
            RECEIPT.verify(*self.args)
        self.private.chmod(0o755)
        with self.assertRaises(ValueError):
            RECEIPT.verify(*self.args)

    def test_untrusted_port_selector_rejects_wrong_pair_package_and_types(self):
        path = RECEIPT.create(*self.args)
        for source, target, manifest in (("other", "target", self.manifest),
                                         ("source", "other", self.manifest),
                                         ("source", "target", b"changed")):
            with self.assertRaises(ValueError):
                RECEIPT.topology_for(self.private, source, target, manifest)
        saved = path.read_text()
        for bad in ([], {"schema": 1}, {**json.loads(saved), "usb_bus": True},
                    {**json.loads(saved), "usb_ports": [False]},
                    {**json.loads(saved), "app_sha256": "bad"}):
            path.write_text(json.dumps(bad))
            with self.assertRaises(ValueError):
                RECEIPT.topology_for(self.private, "source", "target", self.manifest)
        path.write_text(saved)

    def test_invalid_layout_rejected(self):
        for index, value in ((3, (1, ())), (5, b""), (6, b"B"), (7, b"P")):
            with self.subTest(index=index):
                args = list(self.args)
                args[index] = value
                with self.assertRaises(ValueError):
                    RECEIPT.create(*args)
        self.assertFalse((self.private / RECEIPT.NAME).exists())


if __name__ == "__main__":
    unittest.main()
