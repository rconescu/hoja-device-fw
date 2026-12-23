#!/usr/bin/env python3
"""Verify R4K release files or use the bundled ESP32 serial recovery images."""

import argparse
import hashlib
from pathlib import Path
import re
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
IMAGES = ("bootloader.bin", "partition-table.bin")
CHANNELS = {
    "bridge": ("esp32-bridge", "hoja_hci_bridge.bin"),
    "original": ("esp32-installed-release", "ESP32.bin"),
}


def uf2_span(path):
    data = path.read_bytes()
    if not data or len(data) % 512:
        raise ValueError(f"Invalid UF2 size for {path.name}")
    addresses = set()
    blocks = set()
    for offset in range(0, len(data), 512):
        a, b, flags, address, size, number, count, family = struct.unpack_from("<8I", data, offset)
        trailer, = struct.unpack_from("<I", data, offset + 508)
        if (a, b, flags, family, trailer) != (0x0A324655, 0x9E5D5157, 0x2000, 0xE48BFF56, 0x0AB16F30):
            raise ValueError(f"Invalid RP2040 UF2 header in {path.name}")
        if size != 256 or address % 256 or count != len(data) // 512 or number >= count:
            raise ValueError(f"Invalid UF2 block in {path.name}")
        if number in blocks or address in addresses:
            raise ValueError(f"Duplicate UF2 block in {path.name}")
        blocks.add(number)
        addresses.add(address)
    return min(addresses), max(addresses) + 256


def verify(root):
    expected = {}
    for line in (root / "SHA256SUMS").read_text().splitlines():
        checksum, name = line.split("  ", 1)
        relative = Path(name)
        if (relative.is_absolute() or ".." in relative.parts or name in expected
                or not re.fullmatch(r"[0-9a-f]{64}", checksum)):
            raise ValueError("Invalid package manifest entry")
        path = root / relative
        if not path.resolve().is_relative_to(root.resolve()):
            raise ValueError("Package entry resolves outside the bundle")
        if hashlib.sha256(path.read_bytes()).hexdigest() != checksum:
            raise ValueError(f"Integrity check failed for {name}")
        expected[name] = checksum
    layouts = {
        "ram-recovery/gcu-r4k-radio-recovery.uf2": (0x20000000, 0x20042000),
        "gcu-r4k-installed-release/gcu_r4k.uf2": (0x10000000, 0x100F0000),
    }
    for name in ("rp2040/gcu_1.uf2", "gcu-1/gcu_1.uf2"):
        if (root / name).exists():
            layouts[name] = (0x10000000, 0x100EF000)
    standby = "diagnostics/gcu-r4k-standby.uf2"
    if (root / standby).exists() or standby in expected:
        layouts[standby] = (0x20000000, 0x20042000)
    for name, (start, limit) in layouts.items():
        if name not in expected:
            raise ValueError(f"Missing image {name}")
        first, last = uf2_span(root / name)
        if first != start or last > limit:
            raise ValueError(f"Image targets an unexpected address range: {name}")
    for folder, app in CHANNELS.values():
        for name in (*IMAGES, app):
            if f"{folder}/{name}" not in expected:
                raise ValueError(f"Missing image {folder}/{name}")
    return len(expected)


def radio_command(root, port, channel):
    folder, app = CHANNELS[channel]
    bootloader, partitions = (root / folder / name for name in IMAGES)
    if port == "usb":
        executable = [sys.executable, "-E", "-s", "-B", str(root / "tools/esp_usb.py")]
        port = "ch340://"
    else:
        executable = [sys.executable, "-m", "esptool"]
    return executable + ["--chip", "esp32", "--port", port,
            "--baud", "115200", "--before", "no_reset", "--after", "no_reset", "--no-stub",
            "write_flash", "--no-compress", "--flash_mode", "keep", "--flash_freq", "keep",
            "--flash_size", "keep", "0x1000", str(bootloader), "0x8000", str(partitions),
            "0x10000", str(root / folder / app)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("verify")
    radio = commands.add_parser("radio")
    radio.add_argument("channel", choices=CHANNELS)
    radio.add_argument("port", help="Exact macOS /dev/cu.* port of the R4K's CH340, or usb for direct USB")
    operation = radio.add_mutually_exclusive_group()
    operation.add_argument("--probe", action="store_true", help="Read the flash ID through ROM")
    operation.add_argument("--write", action="store_true", help="Apply the verified radio images")
    args = parser.parse_args()
    print(f"Verified {verify(ROOT)} package files.", flush=True)
    if args.action != "radio":
        return
    if args.port != "usb" and not re.fullmatch(r"/dev/cu\.[A-Za-z0-9._-]+", args.port):
        raise ValueError("Use the R4K's exact /dev/cu.* port")
    if not (args.write or args.probe):
        print(f"Plan: write the {args.channel} bootloader, partition table and application to {args.port}.")
        return

    from serial.tools import list_ports
    if args.port != "usb" and not any(port.device == args.port and port.vid == 0x1A86 and port.pid in (0x7522, 0x7523)
               for port in list_ports.comports()):
        raise ValueError("The selected port is not a recognized WCH USB-serial interface")
    command = radio_command(ROOT, args.port, args.channel)
    if args.probe:
        subprocess.run(command[:command.index("write_flash")] + ["flash_id"], check=True)
        return
    # The operator places the ESP32 in ROM download mode before invoking this command.
    # Keep the vendor flash parameters and rely on esptool's post-write flash digest.
    result = subprocess.run(command, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True)
    print(result.stdout, end="")
    if result.returncode or result.stdout.count("Hash of data verified.") != 3:
        raise ValueError("The radio write did not confirm three flash digests. Re-enter ROM and retry.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
