#!/usr/bin/env python3
"""GCU-R4K firmware-pair planner and closed-case backend under qualification.

Normal pair execution remains disabled until closed-case resume is physically
qualified and radio-changing mixed-pair recovery is established. The backend uses the
working application's USB commands and never requests hidden board switches.
"""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import stat
import subprocess
import sys
import time


def sibling(filename, name):
    path = Path(__file__).with_name(filename)
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def pair_for(manifest, name):
    return next(pair for pair in manifest["pairs"] if pair["name"] == name)


def radio_write_command(base, segments, root, preflight):
    """Use the verified recovery kit's esptool invocation and pinned manifest images."""
    if base.count("write_flash") != 1:
        raise ValueError("Recovery kit radio command has no unique write_flash operation")
    marker = base.index("write_flash")
    expected_options = ["--no-compress", "--flash_mode", "keep",
                        "--flash_freq", "keep", "--flash_size", "keep"]
    expected_offsets = [0x1000, 0x8000, 0x10000]
    tail = base[marker + 1:]
    if len(tail) != len(expected_options) + 2 * len(expected_offsets) or \
            tail[:len(expected_options)] != expected_options or \
            tail[len(expected_options)::2] != [hex(offset) for offset in expected_offsets] or \
            len(segments) != len(expected_offsets) or \
            [segment["offset"] for segment in segments] != expected_offsets:
        raise ValueError("Recovery kit radio command or target flash layout changed")
    command = base[:marker + 1] + expected_options
    for segment in segments:
        image = preflight.verified_file(root, segment["image"])
        command.extend((hex(segment["offset"]), str(image)))
    return command


class PhysicalBackend:
    def __init__(self, root, manifest, source_name, target_name, output,
                 preflight, snapshot, kit_launch, kit_recover):
        self.root = root
        self.manifest = manifest
        self.source_name = source_name
        self.target_name = target_name
        self.output = output
        self.preflight = preflight
        self.snapshot = snapshot
        self.launch = kit_launch
        self.recover = kit_recover
        self.kit = preflight.safe_path(root, manifest["recovery"]["directory"])
        self.topology = None
        self.radio_port = None
        self.optional_backups = {}
        self.top_backup = None
        self.top_backup_sha256 = None
        self.package = None  # Set by a reviewed owner package before software ROM entry.
        self.update_link = None
        self.update_app = None
        self.update_boot = None
        self.update_top = None
        self.rp_write_started = False
        self.manifest_file = None
        self.resume_receipt = None

    def _normal_name(self, pair_name):
        pair = pair_for(self.manifest, pair_name)
        stock = pair["rp2040"]["version"] == 1752900969 and pair["esp32"]["version"] == "0xA02C"
        return "GCU-R4K" if stock else "GCU 1"

    def _topology(self, pair_name):
        from calibration import StockUSB
        with StockUSB((self._normal_name(pair_name),)) as pad:
            topology = pad.device.bus, tuple(pad.device.port_numbers or ())
        if not topology[1]:
            raise ValueError("Use a direct USB data cable and keep the same Mac port")
        return topology

    def read_pair(self, pair_name):
        version, radio, blocks = self.preflight.read_device_snapshot(self.root, self.manifest, pair_name)
        topology = self._topology(pair_name)
        if self.topology is None:
            self.topology = topology
            print(f"Source controller USB topology: bus {topology[0]}, ports {' '.join(map(str, topology[1]))}")
        elif topology != self.topology:
            raise ValueError("The controller changed USB ports")
        return {"pair": pair_name, "rp2040": version, "esp32": radio,
                "blocks": tuple(blocks)}

    def save_private_backup(self, source):
        if not self.snapshot.private_destination_allowed(self.output, self.root,
                                                         self.snapshot.checkout_root_for(__file__)):
            raise ValueError("Private backup would be inside the public checkout")
        output = self.snapshot.write_private_snapshot(self.output, source["blocks"],
            source["rp2040"], source["esp32"], self.preflight.CONFIG_SIZES)
        self.snapshot.verify_private_snapshot(output, self.preflight.CONFIG_SIZES)
        print(f"Fresh private configuration backup verified at {output}")
        return output

    def _read_optional_record(self, name):
        from calibration import StockUSB
        helpers = {"rgb-v1": "gcu-rgb-settings.py", "rgb-v2": "gcu-rgb-settings.py",
                   "turbo-v1": "gcu-turbo-settings.py",
                   "sequence-v1": "gcu-sequence-settings.py"}
        if name not in helpers:
            raise ValueError(f"Unknown optional settings record: {name}")
        helper = sibling(helpers[name], "gcu_optional_" + name.replace("-", "_"))
        with StockUSB(("GCU 1",)) as pad:
            if (pad.device.bus, tuple(pad.device.port_numbers or ())) != self.topology:
                raise ValueError("Optional settings reader found a different USB device or port")
            value = helper.read_settings_consistent(pad) if name == "rgb-v2" else \
                helper.read_consistent(pad)
        return helper, value

    def save_optional_records(self, backup, source, names):
        # Fail before either processor write if any declared extension is absent.
        for name in names:
            helper, value = self._read_optional_record(name)
            data = (helper.make_backup_v2 if name == "rgb-v2" else helper.make_backup)(
                source["rp2040"], source["esp32"], value)
            paths = {"rgb-v1": "rgb.gcrb", "rgb-v2": "rgb.gcrb", "turbo-v1": "turbo.gctb",
                     "sequence-v1": "sequence.gcsq"}
            path = backup / paths[name]
            helper.write_private(path, data)
            verify = helper.verify_backup_v2 if name == "rgb-v2" else helper.verify_backup
            if verify(path.read_bytes()) != (source["rp2040"],
                                                                  source["esp32"], value):
                raise ValueError(f"Optional {name} backup failed readback")
            self.optional_backups[name] = value
        print(f"Verified {len(names)} declared optional settings backup(s) beside the nine blocks.")

    def require_optional_records_unchanged(self, names):
        for name in names:
            _, value = self._read_optional_record(name)
            if value != self.optional_backups.get(name):
                raise ValueError(f"Optional {name} settings changed during firmware transition")

    def load_optional_backups(self, names, source_identity):
        files = {"rgb-v1": "rgb.gcrb", "rgb-v2": "rgb.gcrb",
                 "turbo-v1": "turbo.gctb", "sequence-v1": "sequence.gcsq"}
        for name in names:
            if name not in files:
                raise ValueError("Unknown optional record in resume plan")
            path = self.output / files[name]
            if path.is_symlink() or not path.is_file() or \
                    stat.S_IMODE(path.stat().st_mode) & 0o077 or \
                    path.stat().st_size > 0x10000:
                raise ValueError(f"Private {name} backup is absent or shared")
            helper = sibling("gcu-rgb-settings.py" if name.startswith("rgb-") else
                             "gcu-turbo-settings.py" if name == "turbo-v1" else
                             "gcu-sequence-settings.py", "gcu_resume_" + name.replace("-", "_"))
            verify = helper.verify_backup_v2 if name == "rgb-v2" else helper.verify_backup
            rp, radio, value = verify(path.read_bytes())
            if (rp, radio) != source_identity:
                raise ValueError(f"Private {name} backup belongs to another firmware pair")
            self.optional_backups[name] = value

    def _same_port_rom(self):
        if self.topology is None:
            raise ValueError("Source controller USB port was not recorded")
        volume = self.launch.VOLUME
        if volume.is_symlink() or not volume.is_mount() or \
                "Board-ID: RPI-RP2" not in (volume / "INFO_UF2.TXT").read_text():
            raise ValueError("Software-entered RP2040 ROM drive is absent or unexpected")
        from ch340.protocol_ch340 import usb_backend
        helper = sibling("gcu-closed-case-rom-top.py", "gcu_installer_rom_reader")
        device = helper.rom_at(self.topology, usb_backend())
        if device is None:
            raise ValueError("BOOTSEL ROM did not appear at the source controller's USB port")
        return device

    def _enter_rp_rom(self):
        from calibration import COMMAND, StockUSB
        import usb.core
        with StockUSB((self._normal_name(self.source_name),)) as pad:
            if (pad.device.bus, tuple(pad.device.port_numbers or ())) != self.topology:
                raise ValueError("Controller moved from its recorded Mac USB port")
            try:
                pad.write(bytes((COMMAND, 0, 10)))
            except usb.core.USBError:
                pass  # ROM entry can detach the endpoint during the response.
        from ch340.protocol_ch340 import usb_backend
        helper = sibling("gcu-closed-case-rom-top.py", "gcu_installer_rom_wait")
        helper.wait_rom(self.topology, usb_backend())
        return self._same_port_rom()

    def _exit_rp_rom(self):
        if self.package is None:
            raise ValueError("No reviewed owner package for software ROM return")
        helper = sibling("gcu-closed-case-rom-top.py", "gcu_installer_rom_return")
        device = self._same_port_rom()
        picotool = helper.verified_picotool(self.package)
        subprocess.run([str(picotool), "reboot", "-a", *helper.rom_selector(device)],
                       check=True, timeout=15)
        self._wait_pair(self.source_name)

    def _wait_pair(self, pair_name, seconds=15):
        deadline = time.monotonic() + seconds
        while True:
            try:
                return self.read_pair(pair_name)
            except ValueError as error:
                if not str(error).startswith("Connect exactly one matching GCU-R4K") or \
                        time.monotonic() >= deadline:
                    raise
                time.sleep(0.2)

    def _probe_esp_rom(self):
        if self.package is None or self.topology is None:
            raise ValueError("No reviewed owner package or source USB port for ESP32 probe")
        from ch340 import protocol_ch340 as ch340
        helper = sibling("gcu-closed-shell-radio.py", "gcu_installer_radio_probe")
        helper.wait_ch340(ch340, self.topology)
        command = helper.esptool_command(
            self.kit / "runtime/bin/python3.13",
            self.package / "tools/gcu-ch340-auto.py", self.kit, ["flash_id"])
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, timeout=45)
        if result.returncode or "Chip is ESP32" not in result.stdout or \
                "Detected flash size:" not in result.stdout:
            raise ValueError("Software-entered ESP32 ROM flash-ID probe failed")
        self.radio_port = "ch340://"
        print("ESP32 ROM flash ID responded. No flash write requested by this probe.")

    def _capture_private_top_rom(self):
        if self.topology is None or self.top_backup is not None:
            raise ValueError("A fresh, single source-pair ROM backup is required")
        entries = [line.split("  ", 1)[0] for line in
                   (self.kit / "SHA256SUMS").read_text().splitlines()
                   if line.endswith("  tools/libusb-1.0.0.dylib")]
        if len(entries) != 1:
            raise ValueError("Verified recovery-kit libusb is missing or duplicated")
        helper = sibling("gcu-picoboot-read.py", "gcu_installer_top_reader")
        output = self.output / "rp2040-top-64k.bin"
        digest = helper.capture_verified_top(
            self.topology[0], self.topology[1], output, self.launch.VOLUME,
            self.kit / "tools/libusb-1.0.0.dylib", entries[0],
            self.snapshot.checkout_root_for(__file__))
        if output.stat().st_size != helper.TOP_SIZE or \
                hashlib.sha256(output.read_bytes()).hexdigest() != digest:
            raise ValueError("Private ROM backup failed disk readback")
        sidecar = Path(str(output) + ".sha256")
        if sidecar.is_symlink() or not sidecar.is_file() or \
                stat.S_IMODE(sidecar.stat().st_mode) & 0o077 or \
                sidecar.read_text(encoding="ascii") != digest + "\n":
            raise ValueError("Private ROM checksum sidecar is missing or changed")
        self._require_no_unqualified_host_record(output.read_bytes())
        self._require_target_record_capacity(output.read_bytes())
        self.top_backup = output
        self.top_backup_sha256 = digest
        print("Fresh private ROM top-area backup verified before any processor write.")

    @staticmethod
    def _require_no_unqualified_host_record(top):
        inspector = sibling("gcu-host-record-inspect.py", "gcu_installer_host_inspector")
        result = inspector.inspect_pool(top)
        if result["host_record"] != "absent" or inspector.has_host_record_header(top):
            raise ValueError("Private host database detected; host backup/restore gate is not qualified")

    def require_no_host_record(self):
        if self.top_backup is None or self.top_backup.is_symlink() or \
                hashlib.sha256(self.top_backup.read_bytes()).hexdigest() != self.top_backup_sha256:
            raise ValueError("Fresh private ROM backup is missing or changed")
        self._require_no_unqualified_host_record(self.top_backup.read_bytes())

    def _require_target_record_capacity(self, top):
        inspector = sibling("gcu-host-record-inspect.py", "gcu_installer_record_capacity")
        target = pair_for(self.manifest, self.target_name)
        count = self.preflight.record_id_count(target)
        if inspector.optional_ids_at_risk(top, count):
            raise ValueError("Target record ID capacity could overwrite private optional settings")

    def _enter_esp_rom(self):
        from calibration import COMMAND, StockUSB
        with StockUSB((self._normal_name(self.source_name),)) as pad:
            if (pad.device.bus, tuple(pad.device.port_numbers or ())) != self.topology:
                raise ValueError("Controller moved from its recorded Mac USB port")
            pad.write(bytes((COMMAND, 0, 2)))
        try:
            self._probe_esp_rom()
        except BaseException:
            self._exit_esp_rom()
            raise

    def _exit_esp_rom(self):
        prompt = ("Hold the external GCU Power button until it turns off, unplug USB, "
                  "then reconnect to this Mac port holding A. Type READY after it lights: ")
        if input(prompt).strip() != "READY":
            raise ValueError("Normal USB return was not confirmed")
        self._wait_pair(self.source_name)

    def verify_both_rom_routes(self):
        self._enter_rp_rom()
        try:
            self._capture_private_top_rom()
        finally:
            self._exit_rp_rom()
        self._enter_esp_rom()
        self._exit_esp_rom()
        # The sequence immediately rereads the source pair and all nine blocks.

    def require_source_unchanged(self, source_name, source):
        reread = self.read_pair(source_name)
        if reread["blocks"] != source["blocks"]:
            raise ValueError("Settings changed during recovery preflight")

    def enter_and_probe_esp32_rom(self):
        self._enter_esp_rom()

    def enter_and_probe_rp2040_rom(self):
        if self.package is None or self.top_backup is None:
            raise ValueError("Reviewed package and private ROM backup are required before updater entry")
        from calibration import COMMAND, StockUSB
        from ch340.protocol_ch340 import usb_backend
        updater = sibling("gcu-closed-shell-install.py", "gcu_pair_hoja_updater")
        with StockUSB((self._normal_name(self.source_name),)) as pad:
            if (pad.device.bus, tuple(pad.device.port_numbers or ())) != self.topology:
                raise ValueError("Controller moved from its recorded Mac USB port")
            pad.write(bytes((COMMAND, 0, 1)))
        device = updater.wait_device(usb_backend(), self.topology)
        link = updater.HojaLink(device)
        self.update_link = link
        try:
            boot = link.read(0, updater.BOOT_SIZE)
            top = link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET)
            if link.read(0, updater.BOOT_SIZE) != boot or \
                    link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET) != top or \
                    len(top) != 0x10000 or top != self.top_backup.read_bytes():
                raise ValueError("Protected HOJA flash differs from the fresh private ROM backup")
            self.update_app = self.preflight.verified_closed_case_application(
                self.root, pair_for(self.manifest, self.target_name), boot)
            self.update_boot = hashlib.sha256(boot).hexdigest()
            self.update_top = hashlib.sha256(top).hexdigest()
        except BaseException:
            self.safe_stop("rp2040-updater-prewrite")
            raise

    def safe_stop(self, stage):
        """Return a prewrite updater to the app; retain update mode after a partial write."""
        link = self.update_link
        if link is None:
            return
        self.update_link = None
        reboot_to_source = not self.rp_write_started
        try:
            if reboot_to_source:
                link.reboot()
            else:
                print("RP2040 application write may be partial; keep the same Mac port "
                      "and private backup for a reviewed closed-case resume.", file=sys.stderr)
        finally:
            link.close()
        if reboot_to_source:
            self._wait_pair(self.source_name)

    def confirm_processor_write(self, processor, target_name):
        if processor == "esp32":
            raise ValueError("Closed-case two-processor migration lacks qualified mixed-pair recovery")
        if self.top_backup is None or self.top_backup_sha256 is None or \
                self.top_backup.is_symlink() or \
                not self.top_backup.is_file() or \
                stat.S_IMODE(self.top_backup.stat().st_mode) & 0o077 or \
                self.top_backup.stat().st_size != 0x10000 or \
                hashlib.sha256(self.top_backup.read_bytes()).hexdigest() != self.top_backup_sha256:
            raise ValueError("Private ROM top-area backup is missing or changed; no write allowed")
        sidecar = Path(str(self.top_backup) + ".sha256")
        if sidecar.is_symlink() or not sidecar.is_file() or \
                stat.S_IMODE(sidecar.stat().st_mode) & 0o077 or \
                sidecar.read_text(encoding="ascii") != self.top_backup_sha256 + "\n":
            raise ValueError("Private ROM checksum sidecar is missing or changed; no write allowed")
        self._require_no_unqualified_host_record(self.top_backup.read_bytes())
        self._require_target_record_capacity(self.top_backup.read_bytes())
        if processor != "rp2040" or target_name != self.target_name or \
                self.update_link is None or self.update_app is None or self.rp_write_started:
            raise ValueError("Reviewed closed-case RP2040 updater preflight is missing")
        phrase = f"WRITE {processor.upper()} {target_name}"
        if input(f"Type {phrase} to authorize this processor write: ").strip() != phrase:
            raise ValueError("Owner canceled before processor write")
        if self.manifest_file is None or self.update_boot is None or self.update_top is None:
            raise ValueError("Reviewed manifest or protected updater readback is missing")
        boot = self.update_link.read(0, 0x8000)
        top = self.update_link.read(0xF0000, 0x10000)
        if hashlib.sha256(boot).hexdigest() != self.update_boot or \
                hashlib.sha256(top).hexdigest() != self.update_top:
            raise ValueError("Protected updater regions changed before the first write")
        receipt = sibling("gcu-pair-resume-receipt.py", "gcu_pair_resume_receipt")
        manifest_bytes = self.manifest_file.read_bytes()
        self.resume_receipt = receipt.create(
            self.output, self.source_name, self.target_name, self.topology,
            manifest_bytes, self.update_app, boot, top)

    def write_and_verify_esp32(self, target_name):
        raise ValueError("Closed-case two-processor migration lacks qualified mixed-pair recovery")

    def write_and_verify_rp2040(self, target_name):
        if target_name != self.target_name or self.update_link is None or \
                self.update_app is None or self.update_boot is None or self.update_top is None or \
                self.resume_receipt is None or self.manifest_file is None:
            raise ValueError("Reviewed HOJA application preflight is missing")
        updater = sibling("gcu-closed-shell-install.py", "gcu_pair_hoja_write")
        receipt = sibling("gcu-pair-resume-receipt.py", "gcu_pair_resume_write_gate")
        link = self.update_link
        boot = link.read(0, updater.BOOT_SIZE)
        top = link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET)
        if hashlib.sha256(boot).hexdigest() != self.update_boot or \
                hashlib.sha256(top).hexdigest() != self.update_top:
            raise ValueError("Protected flash changed before application write")
        receipt.verify(self.output, self.source_name, self.target_name,
                       self.topology, self.manifest_file.read_bytes(),
                       self.update_app, boot, top)
        self.rp_write_started = True
        link.write_app(self.update_app)
        if hashlib.sha256(link.read(0, updater.BOOT_SIZE)).hexdigest() != self.update_boot or \
                hashlib.sha256(link.read(updater.TOP_OFFSET,
                                         updater.FLASH_SIZE - updater.TOP_OFFSET)).hexdigest() != self.update_top:
            raise ValueError("Protected bootloader or private flash changed during RP2040 update")
        link.reboot()
        link.close()
        self.update_link = None
        self._wait_pair(target_name)

    def require_configuration_unchanged(self, backup, target):
        manifest = self.snapshot.verify_private_snapshot(backup, self.preflight.CONFIG_SIZES)
        hashes = [hashlib.sha256(block).hexdigest() for block in target["blocks"]]
        if hashes != manifest["sha256"]:
            raise ValueError("One or more configuration blocks differ from the private backup")
        print("All nine configuration blocks match the fresh private backup.")

    def resume_rp2040(self, plan):
        """Resume one interrupted app-slot write from an already present HOJA updater.

        This does not enter update mode through the application. The original
        consent receipt, exact owner package and protected flash must all match.
        A failed or canceled resume never automatically writes a rollback.
        """
        if plan["radio_write_required"] or not plan["rp2040_write_required"] or \
                "hosts-v1" in plan["source_optional_records"] or \
                ("hosts-v1" in plan["target_optional_records"] and
                 plan.get("host_introduction_only") is not True):
            raise ValueError("This pair is not qualified for closed-case RP2040-only resume")
        if self.package is None or self.manifest_file is None or self.output is None or \
                not self.snapshot.private_destination_allowed(
                    self.output, self.root, self.snapshot.checkout_root_for(__file__)):
            raise ValueError("Reviewed package and owner-only backup are required for resume")
        source_pair = pair_for(self.manifest, self.source_name)
        saved = self.snapshot.verify_private_snapshot(self.output, self.preflight.CONFIG_SIZES)
        source_identity = (source_pair["rp2040"]["version"],
                           int(source_pair["esp32"]["version"], 16))
        if (saved["rp2040"], saved["esp32"]) != source_identity:
            raise ValueError("Private backup is for another source firmware pair")
        self.load_optional_backups(plan["source_optional_records"], source_identity)
        receipt = sibling("gcu-pair-resume-receipt.py", "gcu_pair_resume_entry")
        manifest_bytes = self.manifest_file.read_bytes()
        topology = receipt.topology_for(self.output, self.source_name,
                                        self.target_name, manifest_bytes)
        self.topology = topology
        from ch340.protocol_ch340 import usb_backend
        updater = sibling("gcu-closed-shell-install.py", "gcu_pair_resume_updater")
        device = updater.wait_device(usb_backend(), topology)
        link = updater.HojaLink(device)
        wrote = False
        restarted = False
        try:
            boot = link.read(0, updater.BOOT_SIZE)
            top = link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET)
            if link.read(0, updater.BOOT_SIZE) != boot or \
                    link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET) != top:
                raise ValueError("Protected flash changed during resume preflight")
            app = self.preflight.verified_closed_case_application(
                self.root, pair_for(self.manifest, self.target_name), boot)
            receipt.verify(self.output, self.source_name, self.target_name,
                           topology, manifest_bytes, app, boot, top)
            self._require_no_unqualified_host_record(top)
            self._require_target_record_capacity(top)
            print("Same-port HOJA updater, exact application, bootloader, private flash, "
                  "and nine-block source backup verified. No write yet.", flush=True)
            phrase = f"RESUME RP2040 {self.target_name}"
            if input(f"Type {phrase} to authorize rewriting the application slot: ").strip() != phrase:
                raise ValueError("Owner canceled before resumed flash write")
            if link.read(0, updater.BOOT_SIZE) != boot or \
                    link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET) != top or \
                    self.manifest_file.read_bytes() != manifest_bytes:
                raise ValueError("Protected flash or package changed after resume consent")
            receipt.verify(self.output, self.source_name, self.target_name,
                           topology, manifest_bytes, app, boot, top)
            wrote = True
            link.write_app(app)
            if link.read(0, updater.BOOT_SIZE) != boot or \
                    link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET) != top:
                raise ValueError("Protected flash changed during resumed RP2040 update")
            link.reboot()
            restarted = True
        finally:
            pending_error = sys.exc_info()[0] is not None
            try:
                link.close()
            except Exception:
                if not pending_error:
                    raise
            if not restarted:
                print("HOJA updater was left in update mode. If its application is "
                      "partial, keep the same Mac port, owner package and private "
                      "receipt for a reviewed resume. No automatic rollback was "
                      "attempted.", file=sys.stderr)
        target = self._wait_pair(self.target_name)
        self.require_configuration_unchanged(self.output, target)
        common_optional = [name for name in plan["source_optional_records"]
                           if name in plan["target_optional_records"]]
        if common_optional:
            self.require_optional_records_unchanged(common_optional)
        print("Resumed RP2040 application and private configuration verified. "
              "Physical gameplay and wake acceptance remain required.")

    def print_physical_acceptance_plan(self):
        print("Next: verify HHL settings and calibration, all inputs, battery/charging, wired and wireless modes, and Switch wake/reconnection. Keep the standalone recovery kit available.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--from-pair", required=True)
    parser.add_argument("--to-pair", required=True)
    parser.add_argument("--reinstall", action="store_true",
                        help="Plan an explicit same-pair rewrite of both processors; execution remains disabled")
    parser.add_argument("--private-backup", type=Path)
    actions = parser.add_mutually_exclusive_group()
    actions.add_argument("--execute", action="store_true", help="Disabled pending closed-case recovery qualification")
    actions.add_argument("--resume-rp2040", action="store_true",
                         help="Resume a prior owner-authorized RP2040 app write from HOJA update mode")
    args = parser.parse_args()
    if args.execute:
        raise ValueError("Unified execution is disabled pending physical closed-case resume "
                         "and mixed-pair recovery qualification. Keep a booting GCU closed; "
                         "use the separately qualified closed-case tools.")
    preflight = sibling("gcu-release-preflight.py", "gcu_preflight")
    plan_module = sibling("gcu-release-plan.py", "gcu_plan")
    snapshot = sibling("gcu-config-snapshot.py", "gcu_snapshot")
    sequence = sibling("gcu-update-sequence.py", "gcu_sequence")
    root = args.package_root.resolve()
    preflight.require(root.is_dir() and not args.package_root.is_symlink(), "Missing package root")
    preflight.require(args.manifest.is_file() and not args.manifest.is_symlink(), "Missing manifest")
    manifest = json.loads(args.manifest.read_text())
    preflight.verify_manifest(root, manifest)
    plan = plan_module.transition_plan(manifest, args.from_pair, args.to_pair,
                                       reinstall=args.reinstall)
    print(json.dumps(plan, indent=2))
    if not args.execute and not args.resume_rp2040:
        print("Plan only. No controller operation requested.")
        return
    if args.resume_rp2040 and args.private_backup is None:
        raise ValueError("--private-backup is required to resume a prior RP2040 write")
    if not (plan["radio_write_required"] or plan["rp2040_write_required"]):
        raise ValueError("Selected pairs require no firmware write")
    if plan["radio_write_required"]:
        raise ValueError("Closed-case two-processor migration lacks qualified mixed-pair recovery")
    if args.private_backup is None:
        raise ValueError("--private-backup is required for execution")
    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))  # Kit was fully verified before importing its code.
    import launch
    import recover
    backend = PhysicalBackend(root, manifest, args.from_pair, args.to_pair,
                              args.private_backup, preflight, snapshot, launch, recover)
    backend.package = args.manifest.parent.resolve()
    backend.manifest_file = args.manifest.resolve()
    if args.resume_rp2040:
        backend.resume_rp2040(plan)
        return
    print("Execution requires the owner at the controller. No write occurs until its exact processor confirmation.")
    try:
        sequence.run_transition(plan, backend)
    except sequence.TransitionFailure as error:
        try:
            backend.safe_stop(error.stage)
        except (OSError, ValueError, subprocess.SubprocessError) as cleanup_error:
            raise ValueError(f"{error}; normal USB return also failed: {cleanup_error}") from error
        raise ValueError(str(error)) from error
    print("Firmware pair and private configuration readback passed. Physical acceptance remains required.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        sys.exit(f"Installation stopped: {error}")
