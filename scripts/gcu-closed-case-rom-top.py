#!/usr/bin/env python3
"""Compare the RP2040 ROM's full private top area with a closed-case backup.

The default plan is offline. --probe uses the working application's USB ROM
entry command, picotool READ, and ROM reboot. It never erases or writes flash.
This is application-dependent entry, not proof of recovery after failed boot.
"""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import time


PAIR = "wake-repair-1798360006-b005"
VERSION = 1798360006
RADIO = 0xB005
PACKAGE = "GCU-R4K-Enhancement-Installed-Hotfix-1798360005"
REFERENCE = "GCU-R4K-Enhancement-Wake-Repair-1798360006"
TOP_SIZE = 0x10000
TOP_START = 0x100F0000


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def verified_picotool(package):
    path = package / "rom/bin/picotool"
    checksums = package / "SHA256SUMS"
    if package.is_symlink() or checksums.is_symlink() or not checksums.is_file():
        raise ValueError("Owner package checksum list is missing or changed")
    entries = [line.split("  ", 1)[0] for line in
               checksums.read_text(encoding="ascii").splitlines()
               if line.endswith("  rom/bin/picotool")]
    if len(entries) != 1 or path.is_symlink() or not path.is_file() or \
            hashlib.sha256(path.read_bytes()).hexdigest() != entries[0]:
        raise ValueError("Pinned owner-package picotool is missing or changed")
    return path


def verified_snapshot(directory, root, snapshot, sizes):
    directory = Path(directory)
    root = Path(root).resolve()
    if directory.is_symlink() or directory.resolve().parent != root or \
            not directory.is_dir() or stat.S_IMODE(directory.stat().st_mode) & 0o077:
        raise ValueError("Use a direct owner-only private capture under GCU-R4K-Local")
    manifest = snapshot.verify_private_snapshot(directory, sizes)
    if (manifest["rp2040"], manifest["esp32"]) != (VERSION, RADIO):
        raise ValueError("Private capture firmware pair differs")
    top = directory / "rp2040-top-64k.bin"
    sidecar = directory / "rp2040-top-64k.bin.sha256"
    receipt = directory / "recovery-capture.json"
    for path in (top, sidecar, receipt):
        if path.is_symlink() or not path.is_file() or \
                stat.S_IMODE(path.stat().st_mode) & 0o077:
            raise ValueError("Private capture file is missing or not owner-only")
    data = top.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if len(data) != TOP_SIZE or sidecar.read_text(encoding="ascii") != digest + "\n":
        raise ValueError("Private top-area capture failed integrity verification")
    metadata = json.loads(receipt.read_text())
    if metadata.get("schema") != 1 or metadata.get("source_pair") != PAIR or \
            metadata.get("rp2040") != VERSION or metadata.get("esp32") != RADIO or \
            metadata.get("private_top_sha256") != digest or \
            type(metadata.get("usb_bus")) is not int or \
            not isinstance(metadata.get("usb_ports"), list) or \
            not metadata["usb_ports"] or \
            any(type(port) is not int or port < 0 for port in metadata["usb_ports"]):
        raise ValueError("Private capture receipt differs from the backup")
    # Earlier captures retained only this bootloader's digest. Validate the
    # exact image whenever a newer capture includes it, without rejecting the
    # owner's existing, still-valid top-area and calibration backup.
    boot = directory / "rp2040-bootloader-32k.bin"
    boot_sidecar = directory / "rp2040-bootloader-32k.bin.sha256"
    if boot.exists() or boot_sidecar.exists() or boot.is_symlink() or boot_sidecar.is_symlink():
        for path in (boot, boot_sidecar):
            if path.is_symlink() or not path.is_file() or \
                    stat.S_IMODE(path.stat().st_mode) & 0o077:
                raise ValueError("Private bootloader capture is missing or not owner-only")
        boot_data = boot.read_bytes()
        boot_hash = hashlib.sha256(boot_data).hexdigest()
        if len(boot_data) != 0x8000 or \
                boot_sidecar.read_text(encoding="ascii") != boot_hash + "\n" or \
                metadata.get("bootloader_sha256") != boot_hash:
            raise ValueError("Private bootloader capture failed integrity verification")
    return data, (metadata["usb_bus"], tuple(metadata["usb_ports"])), tuple(
        (directory / f"block-{index}.bin").read_bytes() for index in range(len(sizes)))


def rom_at(topology, backend):
    import usb.core
    devices = list(usb.core.find(find_all=True, idVendor=0x2E8A,
                                 idProduct=0x0003, backend=backend))
    matches = [device for device in devices
               if (device.bus, tuple(device.port_numbers or ())) == topology]
    return matches[0] if len(devices) == len(matches) == 1 else None


def wait_rom(topology, backend, seconds=15):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        device = rom_at(topology, backend)
        if device is not None:
            return device
        time.sleep(0.1)
    raise ValueError("RP2040 ROM did not appear on the original Mac USB port")


def rom_selector(device):
    return ["--vid", "0x2e8a", "--pid", "0x0003", "--bus", str(device.bus),
            "--address", str(device.address)]


def read_top_twice(picotool, device, private_dir):
    with tempfile.TemporaryDirectory(prefix=".gcu-rom-top-", dir=private_dir) as temp:
        results = []
        for index in range(2):
            output = Path(temp) / f"read-{index}.bin"
            old_umask = os.umask(0o077)
            try:
                result = subprocess.run([str(picotool), "save", "-r", hex(TOP_START),
                                         hex(TOP_START + TOP_SIZE), str(output), "-t", "bin",
                                         *rom_selector(device)], stdout=subprocess.DEVNULL,
                                        stderr=subprocess.PIPE, timeout=30, check=False)
            finally:
                os.umask(old_umask)
            if result.returncode:
                raise ValueError("Pinned picotool ROM read failed")
            data = output.read_bytes()
            if len(data) != TOP_SIZE:
                raise ValueError("RP2040 ROM returned an incomplete private top area")
            results.append(data)
        if results[0] != results[1]:
            raise ValueError("RP2040 ROM top-area reads disagreed")
        return results[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--snapshot", type=Path)
    parser.add_argument("--probe", action="store_true")
    args = parser.parse_args()
    if args.root.is_symlink():
        raise ValueError("Private package root cannot be a symlink")
    root = args.root.resolve()
    package = root / PACKAGE
    reference = root / REFERENCE
    manifest_path = reference / "compatibility.json"
    if package.is_symlink() or reference.is_symlink() or manifest_path.is_symlink() or \
            not manifest_path.is_file():
        raise ValueError("Owner package or installed-pair reference is missing or unsafe")
    preflight = load("gcu_rom_top_preflight", Path(__file__).with_name("gcu-release-preflight.py"))
    snapshot = load("gcu_rom_top_snapshot", Path(__file__).with_name("gcu-config-snapshot.py"))
    capture = load("gcu_rom_top_capture", Path(__file__).with_name("gcu-closed-case-snapshot.py"))
    manifest = json.loads(manifest_path.read_text())
    preflight.verify_manifest(root, manifest)
    picotool = verified_picotool(package)
    if not args.probe:
        print("Plan only: verified packages; no USB or flash operation requested.")
        return
    if args.snapshot is None:
        raise ValueError("--snapshot is required for a live ROM comparison")
    expected_top, topology, blocks = verified_snapshot(args.snapshot, root, snapshot,
                                                       preflight.CONFIG_SIZES)
    before = preflight.read_device_snapshot(root, manifest, PAIR)
    if before[:2] != (VERSION, RADIO) or tuple(before[2]) != blocks:
        raise ValueError("Running pair or settings differ from the private capture")
    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))
    from calibration import COMMAND, StockUSB
    from ch340.protocol_ch340 import usb_backend
    import usb.core
    backend = usb_backend()
    if list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=0x0003,
                          backend=backend)):
        raise ValueError("Unplug other RP2040 BOOTSEL devices before this probe")
    with StockUSB(("GCU 1",)) as pad:
        if (pad.device.bus, tuple(pad.device.port_numbers or ())) != topology:
            raise ValueError("Controller moved from the captured Mac USB port")
        try:
            pad.write(bytes((COMMAND, 0, 10)))
        except usb.core.USBError:
            pass  # The requested ROM reboot can detach the USB endpoint.
    read_error = None
    try:
        device = wait_rom(topology, backend)
        actual_top = read_top_twice(picotool, device, Path(args.snapshot))
        if actual_top != expected_top:
            raise ValueError("ROM top area differs from the verified private capture")
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        read_error = error
    finally:
        device = rom_at(topology, backend)
        if device is not None:
            subprocess.run([str(picotool), "reboot", "-a", *rom_selector(device)],
                           check=True, timeout=12)
    after = capture.read_after_reboot(preflight, root, manifest)
    if after[:2] != before[:2] or after[2] != before[2]:
        raise ValueError("Firmware pair or settings changed after ROM probe")
    if read_error is not None:
        raise read_error
    print("ROM double-read matches the private 64 KiB capture; normal USB restored. No flash write.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        sys.exit(f"Closed-case ROM top-area probe stopped: {error}")
