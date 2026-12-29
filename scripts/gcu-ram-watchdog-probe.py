#!/usr/bin/env python3
"""Non-writing installed-loader watchdog expiry check through SRAM-only UF2.

Plan-only by default. --probe enters RP2040 ROM through the booting GCU's USB
command, loads an exact SRAM image with picotool, waits for the same-port HOJA
updater, reads protected flash, and returns to the installed application.
Never requests a hidden switch or writes persistent flash.
"""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile


PAIR = "wake-repair-1798360006-b005"
VERSION = 1798360006
RADIO = 0xB005
REFERENCE = "GCU-R4K-Enhancement-Wake-Repair-1798360006"
OWNER_PACKAGE = "GCU-R4K-Enhancement-Installed-Hotfix-1798360005"
IMAGE_SHA256 = "ee11aeafeeb3e9e0a85b9403e286277a7a633d0d0164fc084042a55af71a1444"
BOOT_SHA256 = "ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48"
BOOT_START, BOOT_SIZE = 0x10000000, 0x8000
TOP_START, TOP_SIZE = 0x100F0000, 0x10000


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def checked_image(image, uf2_span):
    image = Path(image)
    if image.is_symlink() or not image.is_file() or \
            hashlib.sha256(image.read_bytes()).hexdigest() != IMAGE_SHA256:
        raise ValueError("RAM diagnostic differs from the reviewed UF2")
    first, last = uf2_span(image)
    if first != 0x20000000 or last > 0x20042000 or \
            last - first != image.stat().st_size // 512 * 256:
        raise ValueError("RAM diagnostic has an unexpected RP2040 address span")
    return image


def rom_read(picotool, rom, device, start, size):
    with tempfile.TemporaryDirectory(prefix="gcu-watchdog-read-") as directory:
        path = Path(directory) / "read.bin"
        command = [str(picotool), "save", "-r", hex(start), hex(start + size),
                   str(path), "-t", "bin", *rom.rom_selector(device)]
        subprocess.run(command, check=True, timeout=30, stdout=subprocess.DEVNULL,
                       stderr=subprocess.PIPE)
        data = path.read_bytes()
        if len(data) != size:
            raise ValueError("RP2040 ROM returned an incomplete protected region")
        return hashlib.sha256(data).hexdigest()


def prepare(root, snapshot_path, image):
    root = Path(root)
    if root.is_symlink() or not root.is_dir():
        raise ValueError("Owner-local package root is missing or unsafe")
    root = root.resolve()
    reference = root / REFERENCE
    package = root / OWNER_PACKAGE
    manifest_path = reference / "compatibility.json"
    if reference.is_symlink() or package.is_symlink() or manifest_path.is_symlink() or \
            not manifest_path.is_file():
        raise ValueError("Installed-pair reference or owner package is missing")
    source = Path(__file__).resolve().parent
    preflight = load("gcu_wd_preflight", source / "gcu-release-preflight.py")
    snapshot = load("gcu_wd_snapshot", source / "gcu-config-snapshot.py")
    rom = load("gcu_wd_rom", source / "gcu-closed-case-rom-top.py")
    closed = load("gcu_wd_update", source / "gcu-closed-shell-install.py")
    manifest = json.loads(manifest_path.read_text())
    preflight.verify_manifest(root, manifest)
    top, topology, blocks = rom.verified_snapshot(snapshot_path, root, snapshot,
                                                  preflight.CONFIG_SIZES)
    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    image = checked_image(image, rom.load("gcu_wd_recover",
                          kit / "tools/recover.py").uf2_span)
    picotool = rom.verified_picotool(package)
    return (root, manifest, preflight, rom, closed, topology, picotool,
            image, hashlib.sha256(top).hexdigest(), blocks)


def probe(checked):
    (root, manifest, preflight, rom, closed, topology, picotool,
     image, expected_top, expected_blocks) = checked
    before = preflight.read_device_snapshot(root, manifest, PAIR)
    if before[:2] != (VERSION, RADIO) or tuple(before[2]) != expected_blocks:
        raise ValueError("Running pair or settings differ from the private capture")
    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))
    from calibration import COMMAND, StockUSB
    from ch340.protocol_ch340 import usb_backend
    import usb.core

    backend = usb_backend()
    if list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=0x0003,
                          backend=backend)):
        raise ValueError("Unplug other RP2040 BOOTSEL devices")
    with StockUSB(("GCU 1",)) as pad:
        if (pad.device.bus, tuple(pad.device.port_numbers or ())) != topology:
            raise ValueError("Controller moved from the private capture's USB port")
        try:
            pad.write(bytes((COMMAND, 0, 10)))
        except usb.core.USBError:
            pass  # ROM entry may detach before a USB reply.

    outcome = None
    read_error = None
    try:
        device = rom.wait_rom(topology, backend)
        boot_before = rom_read(picotool, rom, device, BOOT_START, BOOT_SIZE)
        top_before = rom_read(picotool, rom, device, TOP_START, TOP_SIZE)
        if boot_before != BOOT_SHA256:
            raise ValueError("Installed HOJA bootloader differs; RAM test stopped")
        if top_before != expected_top:
            raise ValueError("Protected top flash differs from the private capture")
        subprocess.run([str(picotool), "load", "-v", "-x", str(image), "-t", "uf2",
                        *rom.rom_selector(device)], check=True, timeout=20,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        updater = closed.wait_device(backend, topology, timeout=15)
        link = closed.HojaLink(updater)
        try:
            if hashlib.sha256(link.read(0, BOOT_SIZE)).hexdigest() != boot_before or \
                    hashlib.sha256(link.read(TOP_START - BOOT_START, TOP_SIZE)).hexdigest() != top_before:
                raise ValueError("Protected flash changed during the RAM diagnostic")
            link.reboot()
            outcome = "updater-after-watchdog-expiry"
        finally:
            link.close()
    except (OSError, ValueError, subprocess.SubprocessError, usb.core.USBError) as error:
        read_error = error
    finally:
        device = rom.rom_at(topology, backend)
        if device is not None:
            subprocess.run([str(picotool), "reboot", "-a", *rom.rom_selector(device)],
                           check=True, timeout=12)
        elif outcome is None:
            try:
                updater = closed.update_device(backend, topology)
                link = closed.HojaLink(updater)
                try:
                    link.reboot()
                finally:
                    link.close()
            except (OSError, ValueError, usb.core.USBError):
                pass  # Only an exact same-port updater may receive a reboot.

    capture = load("gcu_wd_return", Path(__file__).with_name("gcu-closed-case-snapshot.py"))
    after = capture.read_after_reboot(preflight, root, manifest)
    if after[:2] != before[:2] or after[2] != before[2]:
        raise ValueError("Normal firmware or nine settings blocks differ after RAM test")
    if read_error is not None:
        raise read_error
    print("Installed loader entered USB update after SRAM watchdog expiry; "
          "bootloader, private top area, normal firmware and settings verified. "
          "No flash write was requested.")
    return outcome


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument("--snapshot", required=True, type=Path)
    parser.add_argument("--image", required=True, type=Path)
    parser.add_argument("--probe", action="store_true")
    args = parser.parse_args()
    checked = prepare(args.root, args.snapshot, args.image)
    if not args.probe:
        print("Plan only: exact SRAM image, owner packages and private capture verified. "
              "No USB or flash operation requested.")
        return
    if not sys.stdin.isatty():
        raise ValueError("The live RAM probe requires an operator at the Mac")
    if input("The controller will switch USB modes. Keep the case closed and "
             "watch its return to normal mode. Type RUN RAM PROBE to continue: ").strip() != "RUN RAM PROBE":
        raise ValueError("Canceled before changing USB mode")
    probe(checked)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        sys.exit(f"Closed-case RAM watchdog probe stopped: {error}")
