#!/usr/bin/env python3
"""Historical GCU-R4K firmware-pair planner; execution is disabled.

The original execution backend prompts for hidden board switches despite
requiring a working USB application. Keep it available for source inspection,
but use the separately qualified closed-case tools for physical operations.
"""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import stat
import subprocess
import sys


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

    def _topology(self, pair_name):
        from calibration import StockUSB
        pair = pair_for(self.manifest, pair_name)
        stock = pair["rp2040"]["version"] == 1752900969 and pair["esp32"]["version"] == "0xA02C"
        with StockUSB(("GCU-R4K" if stock else "GCU 1",)) as pad:
            topology = pad.device.bus, pad.device.port_numbers
        if not topology[1]:
            raise ValueError("Use a direct USB data cable and keep the same Mac port")
        return topology

    def read_pair(self, pair_name):
        if pair_name == self.target_name:
            input("Release SW16, tap SW14 if the RAM helper is running, reconnect to this Mac in normal USB mode, then press Return. ")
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
            if (pad.device.bus, pad.device.port_numbers) != self.topology:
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

    def _same_port_rom(self):
        self.launch.check_volume(self.launch.VOLUME)
        import usb.core
        from ch340.protocol_ch340 import usb_backend
        devices = list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=0x0003,
                                     backend=usb_backend()))
        if len(devices) != 1 or (devices[0].bus, devices[0].port_numbers) != self.topology:
            raise ValueError("BOOTSEL ROM did not appear at the source controller's USB port")

    def _enter_rp_rom(self):
        input("Hold SW15, tap SW14, release SW15, and leave RPI-RP2 mounted. Press Return. ")
        self._same_port_rom()

    def _probe_esp_rom(self):
        self.radio_port = self.launch.radio_port()
        base = self.recover.radio_command(self.kit, self.radio_port, "bridge")
        probe = base[:base.index("write_flash")] + ["flash_id"]
        subprocess.run(probe, check=True)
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

    def _require_target_record_capacity(self, top):
        inspector = sibling("gcu-host-record-inspect.py", "gcu_installer_record_capacity")
        target = pair_for(self.manifest, self.target_name)
        count = self.preflight.record_id_count(target)
        if inspector.optional_ids_at_risk(top, count):
            raise ValueError("Target record ID capacity could overwrite private optional settings")

    def _start_esp_rom_from_rp_rom(self):
        input("Hold SW16 and keep holding through the RAM helper and any later radio write. Press Return. ")
        helper = self.kit / "ram-recovery/gcu-r4k-radio-recovery.uf2"
        self.launch.copy_uf2(helper, "RAM-only radio helper")
        self._probe_esp_rom()

    def _enter_esp_rom(self):
        self._enter_rp_rom()
        self._start_esp_rom_from_rp_rom()

    def verify_both_rom_routes(self):
        self._enter_rp_rom()
        self._capture_private_top_rom()
        self._start_esp_rom_from_rp_rom()
        input("Release SW16, tap SW14, reconnect in normal USB mode, then press Return. ")
        # The sequence immediately rereads the source pair and all nine blocks.

    def require_source_unchanged(self, source_name, source):
        reread = self.read_pair(source_name)
        if reread["blocks"] != source["blocks"]:
            raise ValueError("Settings changed during recovery preflight")

    def enter_and_probe_esp32_rom(self):
        self._enter_esp_rom()

    def enter_and_probe_rp2040_rom(self):
        self._enter_rp_rom()

    def confirm_processor_write(self, processor, target_name):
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
        phrase = f"WRITE {processor.upper()} {target_name}"
        if input(f"Type {phrase} to authorize this processor write: ").strip() != phrase:
            raise ValueError("Owner canceled before processor write")

    def write_and_verify_esp32(self, target_name):
        pair = pair_for(self.manifest, target_name)
        base = self.recover.radio_command(self.kit, self.radio_port, "bridge")
        command = radio_write_command(base, pair["esp32"]["segments"], self.root, self.preflight)
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if result.returncode or result.stdout.count("Hash of data verified.") != 3:
            raise ValueError("ESP32 write did not confirm all three flash digests")
        print("ESP32 bootloader, partition table and application flash digests verified. Release SW16.")

    def write_and_verify_rp2040(self, target_name):
        image = self.preflight.verified_file(self.root, pair_for(self.manifest, target_name)["rp2040"]["image"])
        self._same_port_rom()
        self.launch.copy_uf2(image, f"RP2040 {target_name}")

    def require_configuration_unchanged(self, backup, target):
        manifest = self.snapshot.verify_private_snapshot(backup, self.preflight.CONFIG_SIZES)
        hashes = [hashlib.sha256(block).hexdigest() for block in target["blocks"]]
        if hashes != manifest["sha256"]:
            raise ValueError("One or more configuration blocks differ from the private backup")
        print("All nine configuration blocks match the fresh private backup.")

    def print_physical_acceptance_plan(self):
        print("Next: verify HHL settings and calibration, all inputs, battery/charging, wired and wireless modes, and Switch wake/reconnection. Keep the standalone recovery kit available.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--from-pair", required=True)
    parser.add_argument("--to-pair", required=True)
    parser.add_argument("--private-backup", type=Path)
    parser.add_argument("--execute", action="store_true", help="Disabled legacy hidden-switch route")
    args = parser.parse_args()
    if args.execute:
        raise ValueError("Legacy execution is disabled because it prompts for hidden board switches. "
                         "Keep a booting GCU closed; use the qualified closed-case tools.")
    preflight = sibling("gcu-release-preflight.py", "gcu_preflight")
    plan_module = sibling("gcu-release-plan.py", "gcu_plan")
    snapshot = sibling("gcu-config-snapshot.py", "gcu_snapshot")
    sequence = sibling("gcu-update-sequence.py", "gcu_sequence")
    root = args.package_root.resolve()
    preflight.require(root.is_dir() and not args.package_root.is_symlink(), "Missing package root")
    preflight.require(args.manifest.is_file() and not args.manifest.is_symlink(), "Missing manifest")
    manifest = json.loads(args.manifest.read_text())
    preflight.verify_manifest(root, manifest)
    plan = plan_module.transition_plan(manifest, args.from_pair, args.to_pair)
    print(json.dumps(plan, indent=2))
    if not args.execute:
        print("Plan only. No controller operation requested.")
        return
    if not (plan["radio_write_required"] or plan["rp2040_write_required"]):
        raise ValueError("Selected pairs require no firmware write")
    if args.private_backup is None:
        raise ValueError("--private-backup is required for execution")
    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))  # Kit was fully verified before importing its code.
    import launch
    import recover
    backend = PhysicalBackend(root, manifest, args.from_pair, args.to_pair,
                              args.private_backup, preflight, snapshot, launch, recover)
    print("Execution requires the owner at the controller. No write occurs until its exact processor confirmation.")
    try:
        sequence.run_transition(plan, backend)
    except sequence.TransitionFailure as error:
        raise ValueError(str(error)) from error
    print("Firmware pair and private configuration readback passed. Physical acceptance remains required.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        sys.exit(f"Installation stopped: {error}")
