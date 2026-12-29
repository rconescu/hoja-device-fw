#!/usr/bin/env python3
"""Read volatile Switch disconnect and startup-wake diagnostics from an opt-in GCU build.

The two-byte USB request reads RAM only. It never saves settings or flashes
either processor. Run with the recovery kit's bundled Python for USB support.
"""

import argparse
from pathlib import Path
import struct
import sys
import time

try:
    from usb.core import USBTimeoutError
except ImportError:  # Offline client tests do not require PyUSB.
    USBTimeoutError = TimeoutError

EVENTS = {
    1: "boot", 2: "HID control", 3: "HID disconnect",
    4: "GAP disconnect", 5: "connect failed", 6: "shutdown",
    7: "reconnect grace begin", 8: "reconnect grace end",
    9: "HID channel close",
    10: "wake stage",
}

WAKE_STAGES = {
    1: "mode ineligible", 2: "power snapshot unavailable", 3: "Classic bond absent",
    4: "native bond mismatch", 5: "PMIC source invalid", 6: "host choice excludes wake",
    7: "battery radio release lost power", 8: "battery sample or reserve invalid",
    9: "wake radio release lost power", 10: "bridge or radio start failed",
    11: "HCI identity unconfirmed", 12: "advertising parameters failed",
    13: "advertising data failed", 14: "advertising enable failed",
    15: "advertising enabled",
}


def decode_page(packet, page):
    if (len(packet) != 64 or packet[:3] != bytes((0xB8, 1, page))
            or packet[3] > 7 or any(packet[8 + packet[3] * 8:])):
        raise ValueError("Invalid diagnostic reply; check the opt-in firmware and USB connection")
    sequence = int.from_bytes(packet[4:8], "little")
    entries = [struct.unpack_from("<IBBH", packet, 8 + i * 8)
               for i in range(packet[3])]
    if any(event not in EVENTS for _, event, _, _ in entries):
        raise ValueError("Unknown diagnostic event version")
    return sequence, entries


def read_trace(usb):
    # The ring can change while pages are being read; accept only one generation.
    for _ in range(3):
        snapshots = []
        for page in range(3):
            usb.write(bytes((0xB8, page)))
            end = time.monotonic() + 4
            for _ in range(192):
                if time.monotonic() >= end:
                    break
                try:
                    packet = bytes(usb.read())
                except (TimeoutError, USBTimeoutError):
                    continue
                # WebUSB also streams input and may retain an earlier page.
                if packet[:3] == bytes((0xB8, 1, page)):
                    snapshots.append(decode_page(packet, page))
                    break
            else:
                raise ValueError(f"Diagnostic page {page} did not answer")
            if len(snapshots) != page + 1:
                raise ValueError(f"Diagnostic page {page} did not answer")
        if len({sequence for sequence, _ in snapshots}) != 1:
            continue
        sequence = snapshots[0][0]
        rows = [entry for _, chunk in snapshots for entry in chunk]
        if len(rows) != min(sequence, 16):
            raise ValueError("Incomplete diagnostic ring")
        return sequence, rows
    raise ValueError("Diagnostic ring changed during read; stop inputs and retry")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit", type=Path, default=Path(__file__).resolve().parents[1]
                        / "GCU-R4K-Local/GCU-R4K-Recovery")
    args = parser.parse_args()
    kit = args.kit.resolve()
    if not (kit / "tools/calibration.py").is_file():
        parser.error("Recovery kit tools are missing")
    sys.path.insert(0, str(kit / "tools"))
    from calibration import StockUSB
    with StockUSB(("GCU 1",)) as usb:
        sequence, rows = read_trace(usb)
    print(f"RAM-only trace, {len(rows)} retained events, next sequence {sequence}")
    print("Time is RP2040 microseconds modulo 2^32; aux is an event-specific status.")
    for time_us, event, detail, aux in rows:
        label = WAKE_STAGES.get(detail, "unknown wake stage") if event == 10 else EVENTS[event]
        print(f"{time_us:10d}  {label:30s} detail=0x{detail:02x} aux=0x{aux:04x}")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as error:
        sys.exit(str(error))
