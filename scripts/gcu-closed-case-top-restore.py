#!/usr/bin/env python3
"""Owner-gated private top restoration through a booting GCU's USB ROM command.

The no-flag path checks packages only. --restore can write private flash after
two separate typed confirmations in the existing bounded restore backend.
--trial is a separate, owner-authorized one-sector mutation and restoration
that requires a device-bound private flash-ID receipt. --bind creates that
owner-only receipt through ROM reads and a RAM-only flash-ID probe, with no
controller flash write.
Never use hidden board switches while the controller boots. Physical sector
restoration on this controller is still awaiting qualification.
"""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
from types import SimpleNamespace


PAIR = "wake-repair-1798360006-b005"
VERSION = 1798360006
RADIO = 0xB005
PACKAGE = "GCU-R4K-Enhancement-Installed-Hotfix-1798360005"
REFERENCE = "GCU-R4K-Enhancement-Wake-Repair-1798360006"


def load(filename, name):
    path = Path(__file__).with_name(filename)
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def package_hash(package, relative):
    path = package / relative
    entries = [line.split("  ", 1)[0] for line in
               (package / "SHA256SUMS").read_text(encoding="ascii").splitlines()
               if line.endswith("  " + relative)]
    if len(entries) != 1 or path.is_symlink() or not path.is_file() or \
            hashlib.sha256(path.read_bytes()).hexdigest() != entries[0]:
        raise ValueError(f"Pinned owner package file differs: {relative}")
    return path, entries[0]


def prepare(root, snapshot_dir):
    root = Path(root)
    if root.is_symlink() or not root.is_dir():
        raise ValueError("Owner-local package root is missing or unsafe")
    root = root.resolve()
    package = root / PACKAGE
    reference = root / REFERENCE
    if package.is_symlink() or reference.is_symlink():
        raise ValueError("Owner package path is a symlink")
    manifest_path = reference / "compatibility.json"
    if manifest_path.is_symlink() or not manifest_path.is_file():
        raise ValueError("Installed-pair compatibility manifest is missing")
    preflight = load("gcu-release-preflight.py", "gcu_closed_top_preflight")
    snapshot = load("gcu-config-snapshot.py", "gcu_closed_top_snapshot")
    rom = load("gcu-closed-case-rom-top.py", "gcu_closed_top_rom")
    restore = load("gcu-top-restore-experimental.py", "gcu_closed_top_restore")
    manifest = json.loads(manifest_path.read_text())
    preflight.verify_manifest(root, manifest)
    picotool, picotool_sha = package_hash(package, "rom/bin/picotool")
    libusb, libusb_sha = package_hash(package, "rom/lib/libusb-1.0.0.dylib")
    checked = (root, package, manifest, preflight, snapshot, rom, restore,
               picotool, picotool_sha, libusb, libusb_sha)
    if snapshot_dir is None:
        return checked, None
    saved = rom.verified_snapshot(snapshot_dir, root, snapshot, preflight.CONFIG_SIZES)
    return checked, saved


def restore_from_normal(root, snapshot_dir, *, trial=False, bind=False, prompt=input):
    if trial and bind:
        raise ValueError("Choose only one private operation")
    checked, saved = prepare(root, snapshot_dir)
    (root, package, manifest, preflight, snapshot, rom, restore,
     picotool, picotool_sha, libusb, libusb_sha) = checked
    if saved is None:
        raise ValueError("A verified private capture is required")
    expected_top, topology, expected_blocks = saved
    if not bind:
        digest = hashlib.sha256(expected_top).hexdigest()
        identity = load("gcu-top-backup-identity.py", "gcu_closed_trial_identity")
        if identity.read_receipt(Path(snapshot_dir) / "rp2040-top-64k.bin", digest) is None:
            raise ValueError("Bind the private capture to this flash ID before restoration")
    if trial:
        planner = load("gcu-private-sector-trial.py", "gcu_closed_trial_plan")
        planner.plan_stale_sector_trial(expected_top)
    if bind:
        identity = load("gcu-top-backup-identity.py", "gcu_closed_bind_identity")
        backup_path = Path(snapshot_dir) / "rp2040-top-64k.bin"
        if identity.receipt_path(backup_path).exists() or \
                identity.receipt_path(backup_path).is_symlink():
            raise ValueError("The private capture already has a flash-ID receipt")
    before = preflight.read_device_snapshot(root, manifest, PAIR)
    if before[:2] != (VERSION, RADIO):
        raise ValueError("Running firmware pair differs from the private capture")
    if (trial or bind) and tuple(before[2]) != expected_blocks:
        raise ValueError("Running configuration differs from the private capture")

    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))
    from calibration import COMMAND, StockUSB
    from ch340.protocol_ch340 import usb_backend
    import usb.core

    backend = usb_backend()
    if list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=0x0003,
                          backend=backend)):
        raise ValueError("Unplug other RP2040 BOOTSEL devices before software ROM entry")
    with StockUSB(("GCU 1",)) as pad:
        if (pad.device.bus, tuple(pad.device.port_numbers or ())) != topology:
            raise ValueError("Controller moved from its private capture's Mac USB port")
        try:
            pad.write(bytes((COMMAND, 0, 10)))
        except usb.core.USBError:
            pass  # A successful ROM transition can detach before the USB reply.

    result = None
    leave_rom = False
    capture = load("gcu-closed-case-snapshot.py", "gcu_closed_top_return")
    try:
        rom.wait_rom(topology, backend)
        arguments = SimpleNamespace(
            backup=Path(snapshot_dir) / "rp2040-top-64k.bin", backup_sha256=None,
            picotool=picotool, picotool_sha256=picotool_sha,
            libusb=libusb, libusb_sha256=libusb_sha,
            bus=topology[0], ports=list(topology[1]), volume=Path("/Volumes/RPI-RP2"),
            execute_private_restore=not (trial or bind), execute_stale_trial=trial,
            execute_ram_id_probe=bind)
        try:
            if bind:
                identity = load("gcu-top-backup-identity.py", "gcu_closed_bind_execution")
                result = identity.bind(arguments, prompt=prompt)
            elif trial:
                result = restore.stale_trial(arguments, prompt=prompt)
            else:
                result = restore.restore(arguments, prompt=prompt)
        except BaseException as error:
            leave_rom = bool(getattr(error, "writes_started", False))
            raise
    finally:
        pending_error = sys.exc_info()[0] is not None
        if not leave_rom:
            device = rom.rom_at(topology, backend)
            if device is not None:
                try:
                    subprocess.run([str(picotool), "reboot", "-a", *rom.rom_selector(device)],
                                   check=True, timeout=15)
                except (OSError, subprocess.SubprocessError) as error:
                    if not pending_error:
                        raise
                    print(f"Software ROM return failed: {error}", file=sys.stderr)
                if result is None:
                    try:
                        returned = capture.read_after_reboot(preflight, root, manifest)
                        if returned[:2] != before[:2] or returned[2] != before[2]:
                            raise ValueError("Normal firmware or settings changed during prewrite stop")
                    except (OSError, ValueError) as error:
                        if not pending_error:
                            raise
                        print(f"Normal return could not be verified: {error}", file=sys.stderr)
        else:
            print("Private top write may be partial. Leave BOOTSEL and the backup "
                  "available; do not open a booting controller or retry blindly.",
                  file=sys.stderr)
    after = capture.read_after_reboot(preflight, root, manifest)
    if after[:2] != (VERSION, RADIO) or tuple(after[2]) != expected_blocks:
        raise ValueError("Firmware pair or configuration differs after private restoration")
    if not bind and result["verified_sha256"] != hashlib.sha256(expected_top).hexdigest():
        raise ValueError("Private top readback did not match the verified capture")
    if bind:
        print("Private flash-ID receipt bound to the verified capture. "
              "No controller flash write requested; normal USB and nine blocks match.")
    elif trial:
        print("Stale-sector trial restored its exact original bytes. "
              "Normal USB and nine configuration blocks match the private capture.")
    else:
        print(f"Private top verified; {result['sectors_restored']} changed sector(s). "
              "Normal USB and nine configuration blocks match the private capture.")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--snapshot", type=Path)
    operation = parser.add_mutually_exclusive_group()
    operation.add_argument("--restore", action="store_true")
    operation.add_argument("--trial", action="store_true")
    operation.add_argument("--bind", action="store_true")
    args = parser.parse_args()
    if not args.restore and not args.trial and not args.bind:
        prepare(args.root, None)
        print("Plan only. No USB or flash operation requested. A verified private "
              "capture is required for --bind; separate owner flash authorization "
              "is required for --restore or --trial.")
        return
    if args.snapshot is None:
        raise ValueError("--snapshot is required for a closed-case private operation")
    restore_from_normal(args.root, args.snapshot, trial=args.trial, bind=args.bind)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        sys.exit(f"Closed-case private restore stopped: {error}")
