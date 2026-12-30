#!/usr/bin/env python3
"""Capture the installed GCU-R4K's private top flash without a flash write.

Requires a working RP2040 application and its existing HOJA USB updater.
This is an application-dependent backup, not proof of independent ROM recovery.
Default plan mode does not open USB. --capture enters and exits update mode.
"""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import time


PAIR = "wake-repair-1798360006-b005"
VERSION = 1798360006
RADIO = 0xB005
PACKAGE = "GCU-R4K-Enhancement-Wake-Repair-1798360006"


def select_source(release: str) -> None:
    """Choose a reviewed, read-only capture for the exact installed pair."""
    global PAIR, VERSION, PACKAGE
    if release == "wake-repair-1798360006":
        PAIR = "wake-repair-1798360006-b005"
        VERSION = 1798360006
        PACKAGE = "GCU-R4K-Enhancement-Wake-Repair-1798360006"
    elif release == "wake-grip-diagnostic-1798534803":
        PAIR = "wake-grip-diagnostic-1798534803-b005"
        VERSION = 1798534803
        PACKAGE = "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534804"
    else:
        raise ValueError("Unknown reviewed installed pair")
NORMAL_USB_NOT_READY = (
    "Connect exactly one matching GCU-R4K by USB in Switch mode and close HHL Gamepad Config"
)
NORMAL_USB_DESCRIPTOR_PENDING = (
    "The device has no langid (permission issue, no string descriptors supported or device error)"
)


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def checked_flash_reads(link, updater):
    """Only read operations; fail on a changed bootloader or private top area."""
    boot = link.read(0, updater.BOOT_SIZE)
    if link.read(0, updater.BOOT_SIZE) != boot:
        raise ValueError("HOJA bootloader changed during backup")
    updater.verify_installed_bootloader(boot)
    top = link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET)
    if link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET) != top:
        raise ValueError("Private flash changed during backup")
    return boot, top


def read_after_reboot(preflight, root, manifest, timeout=15):
    """Allow normal USB enumeration, but never retry identity or data mismatch."""
    deadline = time.monotonic() + timeout
    while True:
        try:
            return preflight.read_device_snapshot(root, manifest, PAIR)
        except ValueError as error:
            if str(error) not in (NORMAL_USB_NOT_READY, NORMAL_USB_DESCRIPTOR_PENDING) or \
                    time.monotonic() >= deadline:
                raise
            time.sleep(0.2)


def save_private_capture(destination, root, snapshot, updater, blocks,
                         boot, top, topology, sizes):
    """Atomically publish a checked owner-only backup outside public source."""
    destination = Path(destination)
    root = Path(root)
    if not snapshot.private_destination_allowed(destination, root,
                                                snapshot.checkout_root_for(__file__)) or \
            destination.parent.is_symlink() or not destination.parent.is_dir() or \
            destination.exists() or destination.is_symlink() or \
            destination.resolve().parent != root.resolve():
        raise ValueError("Choose a fresh direct child of the private GCU-R4K-Local folder")
    if len(boot) != updater.BOOT_SIZE or len(top) != updater.FLASH_SIZE - updater.TOP_OFFSET:
        raise ValueError("Incomplete protected flash read")
    updater.verify_installed_bootloader(boot)
    old_umask = os.umask(0o077)
    try:
        temporary = Path(tempfile.mkdtemp(prefix=".gcu-private-capture-", dir=root))
    finally:
        os.umask(old_umask)
    try:
        staged = temporary / "snapshot"
        snapshot.write_private_snapshot(staged, blocks, VERSION, RADIO, sizes)
        boot_hash = hashlib.sha256(boot).hexdigest()
        updater.private_file(staged / "rp2040-bootloader-32k.bin", boot)
        updater.private_file(staged / "rp2040-bootloader-32k.bin.sha256",
                             (boot_hash + "\n").encode("ascii"))
        top_hash = hashlib.sha256(top).hexdigest()
        updater.private_file(staged / "rp2040-top-64k.bin", top)
        updater.private_file(staged / "rp2040-top-64k.bin.sha256",
                             (top_hash + "\n").encode("ascii"))
        receipt = {
            "schema": 1, "hardware": "GCU-R4K", "source_pair": PAIR,
            "rp2040": VERSION, "esp32": RADIO,
            "usb_bus": topology[0], "usb_ports": list(topology[1]),
            "bootloader_sha256": boot_hash,
            "private_top_sha256": top_hash,
            "capture_route": "working-application-HOJA-USB-updater",
        }
        updater.private_file(staged / "recovery-capture.json",
                             (json.dumps(receipt, indent=2) + "\n").encode())
        snapshot.verify_private_snapshot(staged, sizes)
        if (staged / "rp2040-bootloader-32k.bin").read_bytes() != boot or \
                (staged / "rp2040-bootloader-32k.bin.sha256").read_text(
                    encoding="ascii") != boot_hash + "\n":
            raise ValueError("Installed bootloader backup failed disk readback")
        if hashlib.sha256((staged / "rp2040-top-64k.bin").read_bytes()).hexdigest() != top_hash:
            raise ValueError("Private top backup failed disk readback")
        os.rename(staged, destination)
        return receipt
    finally:
        shutil.rmtree(temporary)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True,
                        help="Private GCU-R4K-Local parent of the recovery kit")
    parser.add_argument("--release", default="wake-repair-1798360006",
                        choices=("wake-repair-1798360006",
                                 "wake-grip-diagnostic-1798534803"),
                        help="Exact currently installed source pair")
    parser.add_argument("--output", type=Path, help="Fresh private backup folder")
    parser.add_argument("--capture", action="store_true",
                        help="Read flash through the existing updater and return to normal mode")
    args = parser.parse_args()
    select_source(args.release)
    if args.root.is_symlink():
        raise ValueError("Private package root cannot be a symlink")
    root = args.root.resolve()
    package = root / PACKAGE
    manifest_path = package / "compatibility.json"
    if package.is_symlink() or manifest_path.is_symlink() or \
            not package.is_dir() or not manifest_path.is_file():
        raise ValueError("Verified wake-repair package is missing")
    preflight = load("gcu_capture_preflight", Path(__file__).with_name("gcu-release-preflight.py"))
    snapshot = load("gcu_capture_snapshot", Path(__file__).with_name("gcu-config-snapshot.py"))
    updater = load("gcu_capture_updater", Path(__file__).with_name("gcu-closed-shell-install.py"))
    manifest = json.loads(manifest_path.read_text())
    preflight.verify_manifest(root, manifest)
    print("Verified installed-pair references and offline recovery kit.", flush=True)
    if not args.capture:
        print("Plan only: no USB or flash operation requested.")
        return
    if args.output is None:
        raise ValueError("--output is required for a private capture")
    output = args.output.absolute()
    if output.exists() or output.parent.resolve() != root:
        raise ValueError("Output must be a fresh direct child of GCU-R4K-Local")
    before = preflight.read_device_snapshot(root, manifest, PAIR)
    if before[:2] != (VERSION, RADIO):
        raise ValueError("Installed firmware pair changed")
    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))
    from calibration import COMMAND, StockUSB
    from ch340.protocol_ch340 import usb_backend
    with StockUSB(("GCU 1",)) as pad:
        topology = (pad.device.bus, tuple(pad.device.port_numbers or ()))
        if not topology[1]:
            raise ValueError("Connect the same GCU directly to a Mac USB data port")
        pad.write(bytes((COMMAND, 0, 1)))
    device = updater.wait_device(usb_backend(), topology)
    link = updater.HojaLink(device)
    try:
        boot, top = checked_flash_reads(link, updater)
        save_private_capture(output, root, snapshot, updater, before[2],
                             boot, top, topology, preflight.CONFIG_SIZES)
    finally:
        try:
            link.reboot()
        finally:
            link.close()
    after = read_after_reboot(preflight, root, manifest)
    if after[:2] != before[:2] or after[2] != before[2]:
        raise ValueError("Controller versions or configuration changed after backup")
    print(f"Private top area and nine blocks saved at {output}; normal firmware verified.")
    print("This did not test independent ROM entry or write flash.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"Closed-case backup stopped: {error}")
