"""The exact local radio command uses manifest images and preserved flash settings."""

import importlib.util
import hashlib
import json
from pathlib import Path
import subprocess
import struct
import sys
import tempfile
import zlib
from types import SimpleNamespace
from unittest.mock import Mock, patch
import unittest


ROOT = Path(__file__).resolve().parents[3]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


INSTALLER = load("gcu_installer", ROOT / "scripts/gcu-unified-installer.py")
RECEIPT = load("gcu_pair_resume_receipt", ROOT / "scripts/gcu-pair-resume-receipt.py")
PREFLIGHT = load("gcu_preflight", ROOT / "scripts/gcu-release-preflight.py")
RGB = load("gcu_rgb", ROOT / "scripts/gcu-rgb-settings.py")
TURBO = load("gcu_turbo", ROOT / "scripts/gcu-turbo-settings.py")
SEQUENCE = load("gcu_sequence", ROOT / "scripts/gcu-sequence-settings.py")
HOST = load("gcu_host_inspect", ROOT / "scripts/gcu-host-record-inspect.py")


def synthetic_host_top(version=1, *, crc_valid=True):
    top = bytearray(0x10000)
    payload = bytearray(HOST.HOST_LENGTH)
    struct.pack_into("<IHBB", payload, 0, HOST.HOST_MAGIC, version, 0, 0xFF)
    HOST.HEADER.pack_into(top, 0, HOST.MAGIC, HOST.HOST_ID, 0xFFFF,
                          1, len(payload), zlib.crc32(payload) ^ (not crc_valid))
    top[HOST.HEADER.size:HOST.HEADER.size + len(payload)] = payload
    return bytes(top)


class InstallerTests(unittest.TestCase):
    def test_software_rp2040_rom_entry_uses_same_port_command(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.source_name = "source"
        backend.manifest = {"pairs": [{"name": "source", "rp2040": {"version": 22},
                                       "esp32": {"version": "0xB005"}}]}
        backend.topology = (1, (2,))
        backend._same_port_rom = Mock(return_value="rom")
        writes = []
        class Pad:
            device = SimpleNamespace(bus=1, port_numbers=(2,))
            def __enter__(self): return self
            def __exit__(self, *_): return False
            def write(self, value): writes.append(value)
        waiter = SimpleNamespace(wait_rom=Mock(return_value="rom"))
        modules = {
            "calibration": SimpleNamespace(COMMAND=9, StockUSB=lambda _: Pad()),
            "usb": SimpleNamespace(core=SimpleNamespace(USBError=OSError)),
            "usb.core": SimpleNamespace(USBError=OSError),
            "ch340": SimpleNamespace(protocol_ch340=SimpleNamespace(usb_backend=lambda: "usb")),
            "ch340.protocol_ch340": SimpleNamespace(usb_backend=lambda: "usb"),
        }
        with patch.dict(sys.modules, modules), patch.object(INSTALLER, "sibling", return_value=waiter), \
                patch("builtins.input", side_effect=AssertionError("hidden-button prompt")):
            self.assertEqual(backend._enter_rp_rom(), "rom")
        self.assertEqual(writes, [bytes((9, 0, 10))])
        waiter.wait_rom.assert_called_once_with((1, (2,)), "usb")

    def test_software_rom_exit_uses_pinned_picotool_and_normal_return(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.package = Path("/owner-package")
        backend.source_name = "source"
        backend._same_port_rom = Mock(return_value=SimpleNamespace(bus=1, address=4))
        backend._wait_pair = Mock()
        helper = SimpleNamespace(verified_picotool=Mock(return_value=Path("/pinned/picotool")),
                                 rom_selector=lambda _: ["--bus", "1", "--address", "4"])
        with patch.object(INSTALLER, "sibling", return_value=helper), \
                patch.object(INSTALLER.subprocess, "run") as run, \
                patch("builtins.input", side_effect=AssertionError("hidden-button prompt")):
            backend._exit_rp_rom()
        self.assertEqual(run.call_args.args[0],
                         ["/pinned/picotool", "reboot", "-a", "--bus", "1", "--address", "4"])
        backend._wait_pair.assert_called_once_with("source")

    def test_software_radio_entry_uses_altflash_and_returns_on_probe_failure(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.source_name = "source"
        backend.manifest = {"pairs": [{"name": "source", "rp2040": {"version": 22},
                                       "esp32": {"version": "0xB005"}}]}
        backend.topology = (1, (2,))
        writes = []
        class Pad:
            device = SimpleNamespace(bus=1, port_numbers=(2,))
            def __enter__(self): return self
            def __exit__(self, *_): return False
            def write(self, value): writes.append(value)
        backend._probe_esp_rom = Mock(side_effect=ValueError("injected ROM probe failure"))
        backend._exit_esp_rom = Mock()
        with patch.dict(sys.modules, {"calibration": SimpleNamespace(
                COMMAND=9, StockUSB=lambda _: Pad())}), \
                patch("builtins.input", side_effect=AssertionError("hidden-button prompt")):
            with self.assertRaisesRegex(ValueError, "injected ROM"):
                backend._enter_esp_rom()
        self.assertEqual(writes, [bytes((9, 0, 2))])
        backend._exit_esp_rom.assert_called_once()

    def test_software_radio_probe_uses_same_port_and_auto_reset(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.package = Path("/owner-package")
        backend.kit = Path("/recovery-kit")
        backend.topology = (1, (2,))
        helper = load("gcu_installer_radio_test", ROOT / "scripts/gcu-closed-shell-radio.py")
        result = SimpleNamespace(returncode=0,
                                 stdout="Chip is ESP32\nDetected flash size: 4MB\n")
        with patch.dict(sys.modules, {"ch340": SimpleNamespace(
                protocol_ch340=SimpleNamespace())}), \
                patch.object(INSTALLER, "sibling", return_value=helper), \
                patch.object(helper, "wait_ch340") as wait, \
                patch.object(INSTALLER.subprocess, "run", return_value=result) as run:
            backend._probe_esp_rom()
        wait.assert_called_once_with(unittest.mock.ANY, (1, (2,)))
        command = run.call_args.args[0]
        self.assertEqual(command[command.index("--before") + 1], "default_reset")
        self.assertEqual(command[command.index("--after") + 1], "no_reset")
        self.assertEqual(command[-1], "flash_id")
        self.assertNotIn("write_flash", command)

    def test_closed_case_updater_checks_private_top_and_app_before_consent(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            boot, top = b"B" * 0x8000, b"P" * 0x10000
            backup = root / "rp2040-top-64k.bin"
            backup.write_bytes(top)
            backend = object.__new__(INSTALLER.PhysicalBackend)
            backend.root = root
            backend.package = root / "owner-package"
            backend.source_name = "source"
            backend.target_name = "target"
            backend.manifest = {"pairs": [{"name": "source", "rp2040": {"version": 22},
                                           "esp32": {"version": "0xB005"}},
                                          {"name": "target", "rp2040": {"version": 23},
                                           "esp32": {"version": "0xB005"}}]}
            backend.topology = (1, (2,))
            backend.top_backup = backup
            backend.output = root / "private"
            backend.output.mkdir(mode=0o700)
            (backend.output / "rp2040-top-64k.bin").write_bytes(top)
            (backend.output / "rp2040-top-64k.bin").chmod(0o600)
            backend.topology = (1, (2,))
            backend.manifest_file = root / "compatibility.json"
            backend.manifest_file.write_text("{}")
            backend.resume_receipt = RECEIPT.create(
                backend.output, "source", "target", backend.topology,
                backend.manifest_file.read_bytes(), b"A" * 4096, boot, top)
            backend.update_link = None
            backend.rp_write_started = False
            backend._wait_pair = Mock()
            backend.preflight = SimpleNamespace(
                verified_closed_case_application=Mock(return_value=b"A" * 4096))
            writes = []
            class Pad:
                device = SimpleNamespace(bus=1, port_numbers=(2,))
                def __enter__(self): return self
                def __exit__(self, *_): return False
                def write(self, value): writes.append(value)
            link = SimpleNamespace(read=Mock(side_effect=lambda offset, length:
                boot if offset == 0 else top), reboot=Mock(), close=Mock(), write_app=Mock())
            updater = SimpleNamespace(BOOT_SIZE=0x8000, TOP_OFFSET=0xF0000,
                                      FLASH_SIZE=0x100000,
                                      wait_device=Mock(return_value="update-device"),
                                      HojaLink=Mock(return_value=link))
            modules = {"calibration": SimpleNamespace(COMMAND=9, StockUSB=lambda _: Pad()),
                       "ch340": SimpleNamespace(protocol_ch340=SimpleNamespace(
                           usb_backend=lambda: "usb")),
                       "ch340.protocol_ch340": SimpleNamespace(usb_backend=lambda: "usb")}
            def selected(filename, _):
                return RECEIPT if filename == "gcu-pair-resume-receipt.py" else updater
            with patch.dict(sys.modules, modules), patch.object(INSTALLER, "sibling",
                    side_effect=selected), \
                    patch("builtins.input", side_effect=AssertionError("hidden-button prompt")):
                backend.enter_and_probe_rp2040_rom()
                self.assertEqual(writes, [bytes((9, 0, 1))])
                self.assertEqual(backend.update_app, b"A" * 4096)
                link.write_app.assert_not_called()
                backend.write_and_verify_rp2040("target")
            link.write_app.assert_called_once_with(b"A" * 4096)
            link.reboot.assert_called_once()
            link.close.assert_called_once()
            backend.preflight.verified_closed_case_application.assert_called_once()
            backend._wait_pair.assert_called_once_with("target")

    def test_partial_app_write_stays_in_updater_for_reviewed_resume(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            private = root / "private"
            private.mkdir(mode=0o700)
            boot, top, app = b"B" * 0x8000, b"P" * 0x10000, b"A" * 4096
            (private / "rp2040-top-64k.bin").write_bytes(top)
            (private / "rp2040-top-64k.bin").chmod(0o600)
            manifest = root / "compatibility.json"
            manifest.write_text("{}")
            backend = object.__new__(INSTALLER.PhysicalBackend)
            backend.source_name = "source"
            backend.target_name = "target"
            backend.output = private
            backend.topology = (1, (2,))
            backend.manifest_file = manifest
            backend.update_app = app
            backend.update_boot = hashlib.sha256(boot).hexdigest()
            backend.update_top = hashlib.sha256(top).hexdigest()
            backend.resume_receipt = RECEIPT.create(
                private, "source", "target", backend.topology,
                manifest.read_bytes(), app, boot, top)
            backend.rp_write_started = False
            link = SimpleNamespace(read=Mock(side_effect=lambda offset, length:
                                   boot if offset == 0 else top),
                                   write_app=Mock(side_effect=OSError("injected power loss")),
                                   reboot=Mock(), close=Mock())
            backend.update_link = link
            updater = SimpleNamespace(BOOT_SIZE=0x8000, TOP_OFFSET=0xF0000,
                                      FLASH_SIZE=0x100000)
            with patch.object(INSTALLER, "sibling", side_effect=lambda name, _:
                    RECEIPT if name == "gcu-pair-resume-receipt.py" else updater):
                with self.assertRaisesRegex(OSError, "power loss"):
                    backend.write_and_verify_rp2040("target")
            self.assertTrue(backend.rp_write_started)
            backend.safe_stop("rp2040-write")
            link.reboot.assert_not_called()
            link.close.assert_called_once()

    def test_consent_creates_device_bound_receipt_before_any_app_write(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            private = root / "private"
            private.mkdir(mode=0o700)
            boot, top, app = b"B" * 0x8000, bytes(0x10000), b"A" * 4096
            top_file = private / "rp2040-top-64k.bin"
            top_file.write_bytes(top)
            top_file.chmod(0o600)
            digest = hashlib.sha256(top).hexdigest()
            sidecar = Path(str(top_file) + ".sha256")
            sidecar.write_text(digest + "\n")
            sidecar.chmod(0o600)
            manifest = root / "compatibility.json"
            manifest.write_text('{"hardware":"GCU-R4K"}')
            backend = object.__new__(INSTALLER.PhysicalBackend)
            self.target_schema(backend)
            backend.source_name = "source"
            backend.output = private
            backend.topology = (1, (2,))
            backend.top_backup = top_file
            backend.top_backup_sha256 = digest
            backend.manifest_file = manifest
            backend.update_app = app
            backend.update_boot = hashlib.sha256(boot).hexdigest()
            backend.update_top = digest
            backend.rp_write_started = False
            backend.resume_receipt = None
            link = SimpleNamespace(read=Mock(side_effect=lambda offset, length:
                                   boot if offset == 0 else top), write_app=Mock())
            backend.update_link = link
            with patch.object(INSTALLER, "sibling", side_effect=lambda name, _:
                    RECEIPT if name == "gcu-pair-resume-receipt.py" else HOST), \
                    patch("builtins.input", return_value="NO"):
                with self.assertRaisesRegex(ValueError, "Owner canceled"):
                    backend.confirm_processor_write("rp2040", "candidate")
            self.assertFalse((private / RECEIPT.NAME).exists())
            link.write_app.assert_not_called()
            with patch.object(INSTALLER, "sibling", side_effect=lambda name, _:
                    RECEIPT if name == "gcu-pair-resume-receipt.py" else HOST), \
                    patch("builtins.input", return_value="WRITE RP2040 candidate"):
                backend.confirm_processor_write("rp2040", "candidate")
            self.assertEqual(backend.resume_receipt, private / RECEIPT.NAME)
            RECEIPT.verify(private, "source", "candidate", (1, (2,)),
                           manifest.read_bytes(), app, boot, top)
            link.write_app.assert_not_called()

    def test_prewrite_updater_failure_returns_to_source(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.source_name = "source"
        backend.rp_write_started = False
        backend._wait_pair = Mock()
        link = SimpleNamespace(reboot=Mock(), close=Mock())
        backend.update_link = link
        backend.safe_stop("rp2040-updater-prewrite")
        link.reboot.assert_called_once()
        link.close.assert_called_once()
        backend._wait_pair.assert_called_once_with("source")
        self.assertIsNone(backend.update_link)

    def test_unqualified_execute_stops_before_manifest_or_usb_access(self):
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts/gcu-unified-installer.py"),
             "--package-root", "/missing-owner-package", "--manifest", "/missing-manifest",
             "--from-pair", "source", "--to-pair", "target", "--execute"],
            capture_output=True, text=True, timeout=10)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Unified execution is disabled", result.stderr)
        self.assertNotIn("SW15", result.stderr)

    def test_resume_requires_a_private_backup_before_usb_access(self):
        root = ROOT / "GCU-R4K-Local"
        manifest = root / "GCU-R4K-Enhancement-Installed-Hotfix-1798360005/compatibility.json"
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts/gcu-unified-installer.py"),
             "--package-root", str(root), "--manifest", str(manifest),
             "--from-pair", "installed-1798120004-b005",
             "--to-pair", "experimental-installed-hotfix-1798360005-b005",
             "--resume-rp2040"], capture_output=True, text=True, timeout=15)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("--private-backup is required", result.stderr)
        self.assertNotIn("SW15", result.stderr)

    @staticmethod
    def target_schema(backend, count=9):
        backend.manifest = {"pairs": [{"name": "candidate", "record_id_count": count}]}
        backend.target_name = "candidate"
        backend.preflight = PREFLIGHT

    def test_radio_command_rejects_changed_recovery_kit_layout(self):
        base = ["esptool", "--chip", "esp32", "write_flash", "--no-compress",
                "--flash_mode", "keep", "--flash_freq", "keep", "--flash_size", "keep",
                "0x1000", "old-boot", "0x8000", "old-partitions",
                "0x10000", "old-app"]
        segments = [{"offset": offset, "image": {"path": name}}
                    for offset, name in ((0x1000, "boot"), (0x8000, "partitions"),
                                         (0x10000, "app"))]
        preflight = SimpleNamespace(verified_file=Mock())
        changed = [
            base[:-1],
            base + ["--erase-all"],
            base[:base.index("--flash_mode") + 1] + ["qio"] +
                base[base.index("--flash_mode") + 2:],
            base[:base.index("0x8000")] + ["0x9000"] +
                base[base.index("0x8000") + 1:],
            base + ["write_flash"],
        ]
        for command in changed:
            with self.subTest(command=command):
                with self.assertRaises(ValueError):
                    INSTALLER.radio_write_command(command, segments, ROOT, preflight)
        wrong_segments = [dict(segment) for segment in segments]
        wrong_segments[1]["offset"] = 0x9000
        with self.assertRaisesRegex(ValueError, "layout changed"):
            INSTALLER.radio_write_command(base, wrong_segments, ROOT, preflight)
        preflight.verified_file.assert_not_called()

    def test_optional_reader_rejects_other_usb_port(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.topology = (1, (2,))
        class FakeUSB:
            device = SimpleNamespace(bus=1, port_numbers=(3,))
            def __enter__(self): return self
            def __exit__(self, *_): return False
        helper = SimpleNamespace(read_consistent=Mock(return_value=()))
        with patch.dict(sys.modules, {"calibration": SimpleNamespace(StockUSB=lambda _: FakeUSB())}), \
                patch.object(INSTALLER, "sibling", return_value=helper):
            with self.assertRaisesRegex(ValueError, "different USB device"):
                backend._read_optional_record("rgb-v1")
        helper.read_consistent.assert_not_called()

    def test_private_rom_backup_is_required_before_processor_consent(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        self.target_schema(backend)
        backend.top_backup = None
        backend.top_backup_sha256 = None
        backend.update_link = object()
        backend.update_app = b"A"
        backend.manifest_file = None
        backend.update_boot = None
        backend.update_top = None
        backend.rp_write_started = False
        with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
            with self.assertRaisesRegex(ValueError, "top-area backup"):
                backend.confirm_processor_write("rp2040", "candidate")
        ask.assert_not_called()
        with tempfile.TemporaryDirectory() as directory:
            backup = Path(directory) / "rp2040-top-64k.bin"
            backup.write_bytes(bytes(0x10000))
            backend.top_backup = backup
            backend.top_backup_sha256 = hashlib.sha256(backup.read_bytes()).hexdigest()
            backup.write_bytes(bytes([1]) + bytes(0xFFFF))
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "missing or changed"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_not_called()
            backup.write_bytes(bytes(0x10000))
            backend.top_backup_sha256 = hashlib.sha256(backup.read_bytes()).hexdigest()
            backup.chmod(0o644)
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "missing or changed"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_not_called()
            backup.chmod(0o600)
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "checksum sidecar"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_not_called()
            sidecar = Path(str(backup) + ".sha256")
            sidecar.write_text(backend.top_backup_sha256 + "\n")
            sidecar.chmod(0o600)
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "Reviewed manifest"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_called_once()
            sidecar.write_text("0" * 64 + "\n")
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "checksum sidecar"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_not_called()

    def test_radio_write_is_rejected_before_consent(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        with patch("builtins.input", side_effect=AssertionError("unexpected consent")):
            with self.assertRaisesRegex(ValueError, "mixed-pair recovery"):
                backend.confirm_processor_write("esp32", "candidate")
            with self.assertRaisesRegex(ValueError, "mixed-pair recovery"):
                backend.write_and_verify_esp32("candidate")

    def test_private_rom_capture_failure_returns_before_radio_probe(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.topology = (1, (2,))
        backend.top_backup = None
        backend.top_backup_sha256 = None
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            kit = root / "kit"
            kit.mkdir()
            (kit / "SHA256SUMS").write_text("a" * 64 + "  tools/libusb-1.0.0.dylib\n")
            backend.kit = kit
            backend.output = root
            backend.launch = SimpleNamespace(VOLUME=root / "RPI-RP2")
            backend.snapshot = SimpleNamespace(checkout_root_for=lambda _: root / "public")
            backend._enter_rp_rom = Mock()
            backend._exit_rp_rom = Mock()
            backend._enter_esp_rom = Mock()
            reader = SimpleNamespace(capture_verified_top=Mock(side_effect=ValueError("short ROM read")))
            with patch.object(INSTALLER, "sibling", return_value=reader):
                with self.assertRaisesRegex(ValueError, "short ROM read"):
                    backend.verify_both_rom_routes()
            backend._enter_rp_rom.assert_called_once()
            backend._exit_rp_rom.assert_called_once()
            backend._enter_esp_rom.assert_not_called()

    def test_private_rom_capture_precedes_radio_probe_and_is_hashed(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        self.target_schema(backend)
        backend.topology = (1, (2,))
        backend.top_backup = None
        backend.top_backup_sha256 = None
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            kit = root / "kit"
            kit.mkdir()
            (kit / "SHA256SUMS").write_text("a" * 64 + "  tools/libusb-1.0.0.dylib\n")
            backend.kit = kit
            backend.output = root
            backend.launch = SimpleNamespace(VOLUME=root / "RPI-RP2")
            backend.snapshot = SimpleNamespace(checkout_root_for=lambda _: None)
            order = []
            backend._enter_rp_rom = Mock(side_effect=lambda: order.append("rom"))
            backend._exit_rp_rom = Mock(side_effect=lambda: order.append("rom-return"))
            backend._enter_esp_rom = Mock(side_effect=lambda: order.append("radio"))
            backend._exit_esp_rom = Mock(side_effect=lambda: order.append("radio-return"))
            contents = bytes(0x10000)
            def capture(_, __, output, *args):
                order.append("backup")
                output.write_bytes(contents)
                digest = hashlib.sha256(output.read_bytes()).hexdigest()
                sidecar = Path(str(output) + ".sha256")
                sidecar.write_text(digest + "\n")
                sidecar.chmod(0o600)
                return digest
            reader = SimpleNamespace(TOP_SIZE=0x10000, capture_verified_top=capture)
            def selected(filename, _):
                return HOST if filename == "gcu-host-record-inspect.py" else reader
            with patch.object(INSTALLER, "sibling", side_effect=selected):
                backend.verify_both_rom_routes()
            self.assertEqual(order, ["rom", "backup", "rom-return", "radio", "radio-return"])
            self.assertEqual(backend.top_backup_sha256,
                             hashlib.sha256(backend.top_backup.read_bytes()).hexdigest())
            contents = synthetic_host_top()
            backend.top_backup = None
            backend.top_backup_sha256 = None
            order.clear()
            with patch.object(INSTALLER, "sibling", side_effect=selected), \
                    self.assertRaisesRegex(ValueError, "Private host database"):
                backend.verify_both_rom_routes()
            self.assertEqual(order, ["rom", "backup", "rom-return"])

    def test_private_host_record_blocks_write_confirmation_without_disclosing_keys(self):
        for version, crc_valid in ((1, True), (2, True), (1, False)):
            with self.subTest(version=version, crc_valid=crc_valid):
                top = synthetic_host_top(version, crc_valid=crc_valid)
                self.assertEqual(HOST.inspect_pool(top)["host_record"],
                                 "absent" if not crc_valid else ("valid" if version == 1 else "invalid"))
                with self.assertRaisesRegex(ValueError, "Private host database"):
                    INSTALLER.PhysicalBackend._require_no_unqualified_host_record(top)
        for damaged_offset in (0, 4):
            with self.subTest(damaged_offset=damaged_offset):
                top = bytearray(synthetic_host_top())
                top[damaged_offset] ^= 1
                self.assertEqual(HOST.inspect_pool(top)["host_record"], "absent")
                with self.assertRaisesRegex(ValueError, "Private host database"):
                    INSTALLER.PhysicalBackend._require_no_unqualified_host_record(top)
        with tempfile.TemporaryDirectory() as directory:
            backend = object.__new__(INSTALLER.PhysicalBackend)
            backup = Path(directory) / "rp2040-top-64k.bin"
            backup.write_bytes(synthetic_host_top())
            backup.chmod(0o600)
            digest = hashlib.sha256(backup.read_bytes()).hexdigest()
            sidecar = Path(str(backup) + ".sha256")
            sidecar.write_text(digest + "\n")
            sidecar.chmod(0o600)
            backend.top_backup = backup
            backend.top_backup_sha256 = digest
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "Private host database"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_not_called()

    def test_first_host_record_guard_requires_fresh_unchanged_rom_backup(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        with tempfile.TemporaryDirectory() as directory:
            backup = Path(directory) / "rp2040-top-64k.bin"
            backup.write_bytes(bytes([0xFF]) * 0x10000)
            backend.top_backup = backup
            backend.top_backup_sha256 = hashlib.sha256(backup.read_bytes()).hexdigest()
            with patch.object(INSTALLER, "sibling", return_value=HOST):
                backend.require_no_host_record()
                backup.write_bytes(synthetic_host_top())
                with self.assertRaisesRegex(ValueError, "missing or changed"):
                    backend.require_no_host_record()
                backend.top_backup_sha256 = hashlib.sha256(backup.read_bytes()).hexdigest()
                with self.assertRaisesRegex(ValueError, "Private host database"):
                    backend.require_no_host_record()

    def test_opaque_optional_record_blocks_downgrade_before_consent(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        self.target_schema(backend, 9)
        backend.update_link = object()
        backend.update_app = b"A"
        backend.manifest_file = None
        backend.update_boot = None
        backend.update_top = None
        backend.rp_write_started = False
        top = bytearray([0xFF] * 0x10000)
        HOST.HEADER.pack_into(top, 0, HOST.MAGIC ^ 1, 10, 0xFFFF, 1, 0, 0)
        with tempfile.TemporaryDirectory() as directory:
            backup = Path(directory) / "rp2040-top-64k.bin"
            backup.write_bytes(top)
            backup.chmod(0o600)
            digest = hashlib.sha256(top).hexdigest()
            sidecar = Path(str(backup) + ".sha256")
            sidecar.write_text(digest + "\n")
            sidecar.chmod(0o600)
            backend.top_backup = backup
            backend.top_backup_sha256 = digest
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "record ID capacity"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_not_called()
            self.target_schema(backend, 11)
            with patch("builtins.input", return_value="WRITE RP2040 candidate") as ask:
                with self.assertRaisesRegex(ValueError, "Reviewed manifest"):
                    backend.confirm_processor_write("rp2040", "candidate")
            ask.assert_called_once()

    def test_declared_optional_records_have_private_verified_source_backup(self):
        backend = object.__new__(INSTALLER.PhysicalBackend)
        backend.optional_backups = {}
        turbo = bytes((0xB3, 1, 0, 0)) + bytes(16)
        sequence = tuple(bytes((0xB5, 1, 0, 0, profile)) + bytes(36)
                         for profile in range(4))
        backend._read_optional_record = Mock(side_effect=lambda name:
            {"rgb-v1": (RGB, ()), "rgb-v2": (RGB, (35, ())),
             "turbo-v1": (TURBO, turbo),
             "sequence-v1": (SEQUENCE, sequence)}[name])
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            source = {"rp2040": 1798120022, "esp32": 0xB005}
            names = ["rgb-v1", "turbo-v1", "sequence-v1"]
            backend.save_optional_records(folder, source, names)
            self.assertEqual(RGB.verify_backup((folder / "rgb.gcrb").read_bytes()),
                             (source["rp2040"], source["esp32"], ()))
            self.assertEqual(TURBO.verify_backup((folder / "turbo.gctb").read_bytes()),
                             (source["rp2040"], source["esp32"], turbo))
            self.assertEqual(SEQUENCE.verify_backup((folder / "sequence.gcsq").read_bytes()),
                             (source["rp2040"], source["esp32"], sequence))
            backend.require_optional_records_unchanged(names)
            second = folder / "v2"
            second.mkdir()
            backend.save_optional_records(second, source, ["rgb-v2"])
            self.assertEqual(RGB.verify_backup_v2((second / "rgb.gcrb").read_bytes()),
                             (source["rp2040"], source["esp32"], (35, ())))
            backend._read_optional_record = Mock(return_value=(TURBO,
                turbo[:12] + bytes((2, 50, 100, 0)) + turbo[16:]))
            with self.assertRaisesRegex(ValueError, "changed"):
                backend.require_optional_records_unchanged(["turbo-v1"])

    def test_resume_requires_matching_private_optional_backup(self):
        with tempfile.TemporaryDirectory() as directory:
            backend = object.__new__(INSTALLER.PhysicalBackend)
            backend.output = Path(directory)
            backend.optional_backups = {}
            setting = bytes((0xB3, 1, 0, 0)) + bytes(16)
            path = backend.output / "turbo.gctb"
            path.write_bytes(TURBO.make_backup(10, 0xB005, setting))
            path.chmod(0o600)
            with patch.object(INSTALLER, "sibling", return_value=TURBO):
                backend.load_optional_backups(["turbo-v1"], (10, 0xB005))
                self.assertEqual(backend.optional_backups["turbo-v1"], setting)
                with self.assertRaisesRegex(ValueError, "another firmware pair"):
                    backend.load_optional_backups(["turbo-v1"], (11, 0xB005))
                path.chmod(0o644)
                with self.assertRaisesRegex(ValueError, "absent or shared"):
                    backend.load_optional_backups(["turbo-v1"], (10, 0xB005))

    def test_local_pair_commands_use_three_verified_target_images(self):
        package = ROOT / "GCU-R4K-Local"
        manifest = json.loads((package / "GCU-R4K-Enhancement/compatibility.json").read_text())
        PREFLIGHT.verify_manifest(package, manifest)
        recovery = load("gcu_recover", package / "GCU-R4K-Recovery/tools/recover.py")
        base = recovery.radio_command(package / "GCU-R4K-Recovery", "usb", "bridge")
        for pair in manifest["pairs"]:
            with self.subTest(pair=pair["name"]):
                command = INSTALLER.radio_write_command(base, pair["esp32"]["segments"],
                                                        package, PREFLIGHT)
                self.assertEqual(command[:base.index("write_flash") + 1],
                                 base[:base.index("write_flash") + 1])
                self.assertIn("--flash_mode", command)
                self.assertEqual(command[command.index("--flash_mode") + 1], "keep")
                self.assertNotIn("erase_flash", command)
                self.assertNotIn("write_flash_status", command)
                self.assertEqual(command[-6::2], ["0x1000", "0x8000", "0x10000"])
                self.assertEqual([Path(value).name for value in command[-5::2]],
                                 [Path(part["image"]["path"]).name
                                  for part in pair["esp32"]["segments"]])


if __name__ == "__main__":
    unittest.main()
