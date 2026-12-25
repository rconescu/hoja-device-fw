#!/usr/bin/env python3
"""Read selected official ESP32 ROM code words through its serial bootloader.

Requires the GCU's ESP32 ROM interface already exposed. This does not enter ROM,
write flash, start Bluetooth or extract controller pairing information.
"""

import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import sys


# Pin the owner-local kit before executing its bundled esptool and CH340 driver.
KIT_MANIFEST_SHA256 = "29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377"
# Official ESP-IDF 5.5 esp32.rom.ld CSB entry points, not addresses copied
# from the third-party wake demonstration.
ROM_POINTS = {
    "csb_rx_start": 0x4003972C,
    "csb_rx_stop": 0x40039BB8,
    "csb_tx_enable": 0x4003A1C0,
    "csb_tx_set_data": 0x4003A6C0,
}
WORDS_PER_POINT = 4


def verify_kit(root: Path) -> None:
    manifest = root / "SHA256SUMS"
    if root.is_symlink() or manifest.is_symlink() or not manifest.is_file() or \
            hashlib.sha256(manifest.read_bytes()).hexdigest() != KIT_MANIFEST_SHA256:
        raise ValueError("Recovery kit manifest does not match the pinned owner kit")
    seen = set()
    for line in manifest.read_text().splitlines():
        digest, separator, name = line.partition("  ")
        relative = Path(name)
        if separator != "  " or not re.fullmatch(r"[0-9a-f]{64}", digest) or \
                relative.is_absolute() or ".." in relative.parts or name in seen:
            raise ValueError("Invalid recovery kit manifest entry")
        path = root / relative
        if not path.is_file() or not path.resolve().is_relative_to(root.resolve()) or \
                hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Recovery kit integrity check failed for {name}")
        seen.add(name)
    for required in ("runtime/bin/python3.13", "tools/esp_usb.py",
                     "tools/ch340/protocol_ch340.py"):
        if required not in seen:
            raise ValueError(f"Recovery kit is missing {required}")


def parse_word(output: str, address: int) -> int:
    matches = re.findall(r"^0x([0-9a-fA-F]{8}) = 0x([0-9a-fA-F]{8})$",
                         output, re.MULTILINE)
    values = [int(value, 16) for at, value in matches if int(at, 16) == address]
    if len(values) != 1:
        raise ValueError(f"ROM did not return exactly one word at 0x{address:08X}")
    return values[0]


def command(root: Path, operation: str, *args: str) -> list[str]:
    return [str(root / "runtime/bin/python3.13"), "-E", "-s", "-B",
            str(root / "tools/esp_usb.py"), "--chip", "esp32", "--port", "ch340://",
            "--baud", "115200", "--before", "no_reset", "--after", "no_reset",
            "--no-stub", operation, *args]


def run(root: Path, operation: str, *args: str) -> str:
    # Capture vendor diagnostics: they may include the controller's MAC.
    result = subprocess.run(command(root, operation, *args), capture_output=True,
                            text=True, timeout=15, check=False)
    if result.returncode:
        raise ValueError(f"ESP32 ROM {operation} failed; no firmware write was attempted")
    return result.stdout


def fingerprint(root: Path) -> dict[str, str]:
    verify_kit(root)
    run(root, "flash_id")  # Read-only ROM handshake and flash identity check.
    output = {}
    for name, start in ROM_POINTS.items():
        words = [parse_word(run(root, "read_mem", f"0x{start + 4 * index:08X}"),
                            start + 4 * index) for index in range(WORDS_PER_POINT)]
        data = b"".join(word.to_bytes(4, "little") for word in words)
        output[name] = hashlib.sha256(data).hexdigest()
    return output


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit", type=Path, required=True,
                        help="existing owner-local GCU-R4K-Recovery directory")
    parser.add_argument("--verify-only", action="store_true",
                        help="verify package and command prerequisites without accessing USB")
    args = parser.parse_args()
    root = args.kit.resolve(strict=True)
    if args.verify_only:
        verify_kit(root)
        print("Pinned recovery kit verified; no USB device was accessed.")
        return
    for name, digest in fingerprint(root).items():
        print(f"{name}: SHA-256 {digest}")
    print("Read-only ROM fingerprint complete. ESP32 remains in ROM mode; use the verified reset procedure.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(f"ROM fingerprint stopped: {error}")
