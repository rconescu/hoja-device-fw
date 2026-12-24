#!/usr/bin/env python3
"""Closed-shell five-second wake experiment installer; owner confirmation required."""

import argparse
from hashlib import sha256
from pathlib import Path
import sys
import time

ROOT = Path(__file__).resolve().parent.parent
KIT = ROOT.parent / "GCU-R4K-Recovery"
sys.path.insert(0, str(KIT / "tools"))

from calibration import COMMAND, READ_CONFIG, StockUSB, read_block
from ch340.protocol_ch340 import usb_backend
from launch import BACKUP, candidate_status, check_volume, copy_uf2, load_verified_backup
from recover import uf2_span, verify
import usb.core

BASE_VERSION = 1798120003
NEW_VERSION = 1798120004
IMAGE = ROOT / "rp2040/gcu_r4k.uf2"
ROLLBACK_IMAGE = ROOT / "rp2040/previous_1798120003.uf2"
EXPECTED = {
    "Install.command",
    "README.md",
    "offline-qualification.txt",
    "source-revisions.txt",
    "tools/install.py",
    "rp2040/gcu_r4k.uf2",
    "rp2040/gcu_r4k.bin",
    "rp2040/previous_1798120003.uf2",
    "esp32-bridge/bootloader.bin",
    "esp32-bridge/hoja_hci_bridge.bin",
    "esp32-bridge/partition-table.bin",
}


def verify_package():
    found = set()
    for line in (ROOT / "SHA256SUMS").read_text().splitlines():
        digest, relative = line.split("  ", 1)
        if relative not in EXPECTED or relative in found or len(digest) != 64:
            raise ValueError("Unexpected candidate checksum entry")
        path = ROOT / relative
        if path.is_symlink() or sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Candidate checksum mismatch: {relative}")
        found.add(relative)
    if found != EXPECTED:
        raise ValueError("Candidate checksum list is incomplete")
    for image in (IMAGE, ROLLBACK_IMAGE):
        lo, hi = uf2_span(image)
        if lo != 0x10000000 or hi > 0x100EF000:
            raise ValueError(f"UF2 is outside the R4K RP2040 flash range: {image.name}")
    print(f"Verified {len(found)} candidate package files and R4K UF2 flash span.")
    print(f"Verified {verify(KIT)} standalone recovery kit files.")
    load_verified_backup(BACKUP)
    print("Private calibration backup integrity verified.")


def snapshot():
    with StockUSB(("GCU 1",)) as pad:
        topology = pad.device.bus, pad.device.port_numbers
        if not topology[1]:
            raise ValueError("Use a direct USB data cable to this Mac")
        # All nine active WebUSB blocks: trigger travel is in hover block 1,
        # not the reserved legacy trigger block 4. Also guard mappings and
        # Classic bond fields across the application-only update.
        calibration = tuple(sha256(read_block(pad, READ_CONFIG, block)).digest()
                            for block in range(9))
    return topology, calibration


def wait_for_rom(topology):
    backend = usb_backend()
    for attempt in range(2):
        deadline = time.monotonic() + (12 if attempt == 0 else 20)
        same_port_rom_seen = False
        while time.monotonic() < deadline:
            devices = list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=0x0003,
                                         backend=backend))
            same_port_rom = len(devices) == 1 and (devices[0].bus, devices[0].port_numbers) == topology
            if same_port_rom:
                same_port_rom_seen = True
                try:
                    check_volume(Path("/Volumes/RPI-RP2"))
                    return
                except ValueError:
                    pass  # macOS may need a cable reconnect before it mounts the ROM drive.
            time.sleep(0.2)
        if attempt == 0 and same_port_rom_seen:
            input("RP2040 ROM is at the same USB port, but RPI-RP2 did not mount. "
                  "Unplug and reconnect the USB cable to that port without holding buttons, "
                  "then press Return. No flash has been written. ")
            continue
        break
    raise TimeoutError("Same-port RP2040 ROM and RPI-RP2 drive did not appear; no flash was written")


def preflight(expected_version=BASE_VERSION):
    verify_package()
    candidate_status(expected_version)
    topology, calibration = snapshot()
    print("Read-only preflight passed: baseline firmware, bridge, nine active configuration blocks and package hashes.")
    return topology, calibration


def install(rollback=False):
    start_version = NEW_VERSION if rollback else BASE_VERSION
    target_version = BASE_VERSION if rollback else NEW_VERSION
    image = ROLLBACK_IMAGE if rollback else IMAGE
    action = "ROLLBACK" if rollback else "INSTALL"
    topology, calibration = preflight(start_version)
    if input(f"{'Restore' if rollback else 'Install'} RP2040 build {target_version}? Type {action} to enter BOOTSEL: ").strip() != action:
        print("Canceled before any device change.")
        return
    with StockUSB(("GCU 1",)) as pad:
        if (pad.device.bus, pad.device.port_numbers) != topology:
            raise ValueError("Controller changed USB ports; no flash was written")
        try:
            pad.write(bytes((COMMAND, 0, 10)))  # Existing software BOOTSEL command.
        except usb.core.USBError:
            pass  # USB can detach during the accepted reset.
    wait_for_rom(topology)
    verify_package()  # Recheck the exact image immediately before the write prompt.
    try:
        copy_uf2(image, f"RP2040 build {target_version}")
    except Exception:
        print("If RPI-RP2 remains mounted, unplug and reconnect USB to return to the prior firmware.")
        print("If normal firmware does not return, use the separate GCU-R4K-Recovery kit.")
        raise
    input("Reconnect the GCU to this Mac with A held for wired Switch mode, then press Return. ")
    candidate_status(target_version)
    _, after = snapshot()
    if after != calibration:
        raise ValueError("Settings or calibration changed; compare the private full-configuration snapshot")
    print("RP2040 version, ESP32 0xB005 and all nine active configuration blocks verified.")
    if rollback:
        print("Previous build restored. Verify HHL configuration and Classic gameplay.")
    else:
        print("Next: verify HHL configuration and Classic gameplay, then test sleep shutdown and A + Power wake.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--verify-only", action="store_true")
    mode.add_argument("--preflight", action="store_true")
    mode.add_argument("--install", action="store_true")
    mode.add_argument("--rollback", action="store_true")
    options = parser.parse_args()
    if options.verify_only:
        verify_package()
    elif options.preflight:
        preflight()
    elif options.rollback:
        install(rollback=True)
    else:
        install()


if __name__ == "__main__":
    main()
