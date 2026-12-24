#!/usr/bin/env python3
"""Read only: check whether the GCU-R4K saved its own native Switch 2 bond.

The controller briefly enters RP2040 ROM BOOTSEL. This reads the record pool,
reports only metadata, deletes the temporary private dump and reboots the app.
It never writes flash or prints pairing addresses or keys.
"""

import argparse
import binascii
from pathlib import Path
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

ROOT = Path(__file__).resolve().parent.parent
KIT = ROOT / "GCU-R4K-Local/GCU-R4K-Recovery"
PRIVATE = ROOT / "GCU-R4K-Local/Wake Goal Bench/Private"
sys.path.insert(0, str(KIT / "tools"))

from calibration import COMMAND, READ_CONFIG, StockUSB, read_block
from ch340.protocol_ch340 import usb_backend
from launch import candidate_status
import usb.core

POOL_BEGIN = 0x100F0000
POOL_END = 0x100FC000
SECTOR = 4096
HEADER = struct.Struct("<IHHIII")
PAIRING = struct.Struct("<IHH6s6s16s")


def bond_status(pool: bytes, own_mac: bytes) -> tuple[bool, int]:
    if len(pool) != POOL_END - POOL_BEGIN:
        raise ValueError("Record pool read has the wrong length")
    newest = None
    for offset in range(0, len(pool), SECTOR):
        magic, record_id, _, seq, length, crc = HEADER.unpack_from(pool, offset)
        if magic != 0x43455248 or record_id != 6 or length != PAIRING.size:
            continue
        payload = pool[offset + HEADER.size:offset + HEADER.size + length]
        if binascii.crc32(payload) != crc:
            continue
        if newest is None or seq > newest[0]:
            newest = (seq, payload)
    if newest is None:
        return False, 0
    magic, version, _, device, host, key = PAIRING.unpack(newest[1])
    valid = (magic == 0x4B50324E and version == 1 and device == own_mac and
             host not in (bytes(6), bytes([0xFF]) * 6) and
             key not in (bytes(16), bytes([0xFF]) * 16))
    return valid, newest[0]


def rom_at(topology):
    found = [dev for dev in usb.core.find(find_all=True, idVendor=0x2E8A,
                                          idProduct=0x0003, backend=usb_backend())
             if (dev.bus, dev.port_numbers) == topology]
    return found[0] if len(found) == 1 else None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--picotool", type=Path, default=ROOT / ".git/qualification/picotool-usb/picotool")
    args = parser.parse_args()
    picotool = args.picotool.resolve(strict=True)
    if PRIVATE.stat().st_mode & 0o077:
        raise ValueError("Private diagnostic directory must be owner-only")
    candidate_status(1798120001)
    with StockUSB(("GCU 1",)) as pad:
        topology = pad.device.bus, pad.device.port_numbers
        identity = read_block(pad, READ_CONFIG, 0)
        if len(identity) != 64 or identity[0] != 0x14 or identity[2] & 1 or not any(identity[2:8]):
            raise ValueError("Unexpected R4K identity block")
        own_mac = bytearray(identity[2:8])
        own_mac[5] = (own_mac[5] + 2) & 0xFF
        try:
            pad.write(bytes((COMMAND, 0, 10)))
        except usb.core.USBError:
            pass  # USB can detach during the requested software BOOTSEL reset.

    deadline = time.monotonic() + 12
    while (rom := rom_at(topology)) is None and time.monotonic() < deadline:
        time.sleep(0.1)
    if rom is None:
        raise TimeoutError("GCU RP2040 ROM did not appear at the same USB port")
    select = ["--vid", "0x2e8a", "--pid", "0x0003", "--bus", str(rom.bus),
              "--address", str(rom.address)]
    try:
        with TemporaryDirectory(prefix="native-bond-read-", dir=PRIVATE) as directory:
            image = Path(directory) / "pool.bin"
            subprocess.run([str(picotool), "save", "-r", hex(POOL_BEGIN), hex(POOL_END),
                            str(image), "-t", "bin", *select], check=True, timeout=25,
                           stdout=subprocess.DEVNULL)
            present, seq = bond_status(image.read_bytes(), bytes(own_mac))
        if present:
            print("Native own-identity pairing record: valid; sequence:", seq)
        elif seq:
            print("Native own-identity pairing record: stored but invalid for this GCU")
        else:
            print("Native own-identity pairing record: no whole record ID 6")
    finally:
        rom = rom_at(topology)
        if rom is not None:
            subprocess.run([str(picotool), "reboot", "-a", "--vid", "0x2e8a",
                            "--pid", "0x0003", "--bus", str(rom.bus),
                            "--address", str(rom.address)], check=True, timeout=12)
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        try:
            candidate_status(1798120001)
            print("Normal controller firmware restored after read-only check.")
            return
        except (ValueError, usb.core.USBError):
            time.sleep(0.3)
    print("ROM reboot was sent; reconnect USB with A held if normal USB mode does not appear.")


if __name__ == "__main__":
    main()
