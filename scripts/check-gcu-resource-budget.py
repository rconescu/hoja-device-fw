#!/usr/bin/env python3
"""Read-only RP2040 link-map budget gate for a reviewed GCU-R4K build.

This checks application flash and the linked RAM high-water address. It does
not measure runtime stack, heap usage, CPU load or gameplay latency.
"""

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys


REGION = re.compile(r"^(FLASH|RAM|SCRATCH_X|SCRATCH_Y)\s+0x([0-9a-fA-F]+)\s+0x([0-9a-fA-F]+)\b", re.M)
SECTION = re.compile(r"^\.([A-Za-z0-9_.]+)\s+0x([0-9a-fA-F]+)\s+0x([0-9a-fA-F]+)\b", re.M)


def measure(map_text: str, binary: bytes) -> dict:
    regions = {name: (int(start, 16), int(length, 16))
               for name, start, length in REGION.findall(map_text)}
    if set(regions) != {"FLASH", "RAM", "SCRATCH_X", "SCRATCH_Y"}:
        raise ValueError("Expected four GCU-R4K linker memory regions")
    flash_start, flash_capacity = regions["FLASH"]
    ram_start, ram_capacity = regions["RAM"]
    if flash_start != 0x10000000 or ram_start != 0x20000000 or not binary:
        raise ValueError("Unexpected RP2040 memory layout or empty binary")
    if len(binary) > flash_capacity:
        raise ValueError("Application binary exceeds the linker FLASH region")
    high = ram_start
    scratch = {"SCRATCH_X": 0, "SCRATCH_Y": 0}
    ram_sections = 0
    for _, address_hex, size_hex in SECTION.findall(map_text):
        address, size = int(address_hex, 16), int(size_hex, 16)
        if not size:
            continue
        end = address + size
        if ram_start <= address < ram_start + ram_capacity:
            if end > ram_start + ram_capacity:
                raise ValueError("A linked section crosses the RAM boundary")
            high = max(high, end)
            ram_sections += 1
        for name in scratch:
            origin, capacity = regions[name]
            if origin <= address < origin + capacity:
                if end > origin + capacity:
                    raise ValueError(f"A linked section crosses {name}")
                scratch[name] += size
    if not ram_sections or not all(scratch.values()):
        raise ValueError("Map lacks linked RAM or both scratch stacks")
    return {"flash_bytes": len(binary), "flash_capacity": flash_capacity,
            "linked_ram_bytes": high - ram_start, "ram_capacity": ram_capacity,
            "scratch_stack_bytes": scratch}


def check(result: dict, max_flash_percent: int = 75,
          max_linked_ram_percent: int = 70) -> None:
    if not 1 <= max_flash_percent <= 100 or not 1 <= max_linked_ram_percent <= 100:
        raise ValueError("Invalid resource budget")
    if result["flash_bytes"] * 100 > result["flash_capacity"] * max_flash_percent:
        raise ValueError("Application flash exceeds the reviewed budget")
    if result["linked_ram_bytes"] * 100 > result["ram_capacity"] * max_linked_ram_percent:
        raise ValueError("Linked RAM exceeds the reviewed budget")
    if min(result["scratch_stack_bytes"].values()) < 2048:
        raise ValueError("A scratch-bank stack is below the reviewed 2 KiB reservation")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--map", type=Path, required=True)
    parser.add_argument("--bin", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True,
                        help="Build manifest containing the binary checksum")
    args = parser.parse_args()
    binary = args.bin.read_bytes()
    manifest = json.loads(args.manifest.read_text())
    if manifest.get("checksum") != hashlib.sha256(binary).hexdigest():
        raise ValueError("Build manifest does not bind this binary")
    result = measure(args.map.read_text(), binary)
    check(result)
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, json.JSONDecodeError) as error:
        sys.exit(f"Resource check stopped: {error}")
