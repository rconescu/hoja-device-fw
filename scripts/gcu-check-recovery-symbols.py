#!/usr/bin/env python3
"""Fail a GCU-R4K build if its application omits closed-case entry points.

Symbol retention is a necessary release check, not evidence that the running
application can reach these functions or that a nonbooting app can recover.
"""

import argparse
from pathlib import Path
import re
import subprocess


FLASH_APP_START = 0x10008000
FLASH_APP_END = 0x100EF000
REQUIRED = (
    "hoja_init",                 # Main application path and boot input capture
    "boot_init",                 # External ZL/ZR + Plus entry chords
    "sys_hal_bootloader",        # HOJA USB updater request
    "sys_hal_rom_bootloader",    # RP2040 immutable ROM command
    "sys_hal_reboot",            # Software return/restart
    "_gamepad_config_command",   # WebUSB ROM/updater/ALTFLASH commands
    "transport_usb_init",       # Normal USB control transport
)


def check(elf: Path, nm: str) -> None:
    if not elf.is_file():
        raise ValueError(f"GCU-R4K ELF is missing: {elf}")
    result = subprocess.run((nm, "--defined-only", str(elf)),
                            capture_output=True, text=True, check=True)
    found = {}
    for line in result.stdout.splitlines():
        match = re.fullmatch(r"([0-9a-fA-F]+)\s+([Tt])\s+(\S+)", line.strip())
        if match and match.group(3) in REQUIRED:
            found[match.group(3)] = int(match.group(1), 16)
    missing = [name for name in REQUIRED if name not in found]
    misplaced = [name for name, address in found.items()
                 if not FLASH_APP_START <= address < FLASH_APP_END]
    if missing or misplaced:
        raise ValueError(f"GCU-R4K closed-case entry functions missing={missing}, "
                         f"outside_app={misplaced}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("elf", type=Path)
    parser.add_argument("--nm", default="arm-none-eabi-nm")
    args = parser.parse_args()
    check(args.elf, args.nm)
    print("GCU-R4K closed-case entry symbols retained in application flash; "
          "runtime entry and return remain physical qualification gates.")


if __name__ == "__main__":
    main()
