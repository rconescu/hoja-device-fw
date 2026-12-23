#!/usr/bin/env python3
"""Read GCU-R4K acceptance evidence or run its bounded SRAM standby diagnostic."""

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
from statistics import median
import sys
import time

from calibration import READ_CONFIG, READ_STATIC, StockUSB, read_block
from launch import ROOT, copy_uf2, verify_kit


def gap_summary(gaps):
    if not gaps:
        return None
    values = sorted(gaps)
    def percentile(q):
        return values[math.ceil(len(values) * q) - 1]
    return dict(min=values[0], median=median(values), p95=percentile(0.95),
                p99=percentile(0.99), max=values[-1])


def metadata(usb):
    device = read_block(usb, READ_STATIC, 0, 802)
    name = device[:16].split(b"\0", 1)[0]
    if name not in (b"GCU-R4K", b"GCU 1"):
        raise ValueError("Unexpected controller identity in WebUSB.")
    old = name == b"GCU-R4K"
    radio = read_block(usb, READ_STATIC, 6, 5 if old else 63)
    radio_offset = 0 if old else 25
    inputs = read_block(usb, READ_STATIC, 1)
    home = None
    if not old:
        home = next((offset // 10 for offset in range(0, min(len(inputs), 360), 10)
                     if inputs[offset + 1:offset + 9].split(b"\0", 1)[0].lower() == b"home"), None)
    return dict(device=name.decode("ascii"), rp2040=int.from_bytes(device[704:708], "little"),
                esp32=f"0x{int.from_bytes(radio[radio_offset:radio_offset + 2], 'little'):04X}",
                home_slot=home)


def sample(usb, seconds, home_slot, sticks=False, legacy=False):
    from usb.core import USBError, USBTimeoutError

    report_id = 0xfe if sticks and not legacy else 0xff
    if not legacy:
        usb.write(bytes((5, 0, report_id)))  # Volatile stream selection only.
    start = time.monotonic_ns()
    last = None
    count = 0
    timeouts = 0
    usb_error = None
    gaps = []
    charges = set()
    edges = []
    held = None
    ranges = None
    while (time.monotonic_ns() - start) / 1e9 < seconds:
        try:
            data = usb.read(timeout=250)
        except USBTimeoutError:
            timeouts += 1
            continue
        except USBError as error:
            usb_error = str(error)
            break
        stamp = time.monotonic_ns()
        minimum_length = 36 if legacy else (31 if sticks else 53)
        if len(data) < minimum_length or data[0] != report_id:
            continue
        count += 1
        if last is not None:
            gaps.append((stamp - last) / 1e6)
        last = stamp
        if not legacy:
            charges.add((data[2], bool(data[1] & 1), bool(data[1] & 2)))
        imu_offset = 16 if legacy else 3
        axes = [int.from_bytes(data[offset:offset + 2], "little", signed=True)
                for offset in range(imu_offset, imu_offset + 12, 2)]
        if sticks:
            offsets = (*range(1, 9, 2), *range(28, 36, 2)) if legacy else range(15, 31, 2)
            axes.extend(int.from_bytes(data[offset:offset + 2], "big") - 2048
                        for offset in offsets)
        elif legacy or home_slot is not None:
            current = bool(data[11] & 2) if legacy else bool(data[17 + home_slot] & 0x80)
            if current != held:
                edges.append(dict(ms=(stamp - start) / 1e6, pressed=current))
                held = current
        if ranges is None:
            ranges = [(value, value) for value in axes]
        else:
            ranges = [(min(low, value), max(high, value))
                      for (low, high), value in zip(ranges, axes)]

    return dict(reports=count, rate_hz=count * 1e9 / (time.monotonic_ns() - start),
                host_interarrival_ms=gap_summary(gaps), home=edges, battery=None if legacy else sorted(charges),
                ranges=ranges, read_timeouts=timeouts, usb_error=usb_error)


def collect(seconds, sticks):
    with StockUSB(("GCU-R4K", "GCU 1")) as usb:
        result = metadata(usb)
        result["utc"] = datetime.now(timezone.utc).isoformat()
        # Same-firmware comparisons can detect a reset/failed save without
        # copying either raw calibration or device-specific wireless data.
        result["calibration"] = {}
        for name, index in (("sticks", 2), ("triggers", 4), ("imu", 5)):
            block = read_block(usb, READ_CONFIG, index)
            result["calibration"][name] = dict(version=block[0], length=len(block),
                                              sha256=hashlib.sha256(block).hexdigest())
        print("Sampling now. " + ("Move both sticks through their ranges." if sticks else
                                  "Press HOME several times and move the controller."), file=sys.stderr)
        result["stream"] = sample(usb, seconds, result["home_slot"], sticks,
                                  legacy=result["device"] == "GCU-R4K")
        if not result["stream"]["reports"] and result["stream"]["usb_error"] is None:
            raise ValueError("No live input reports. Reconnect in wired Switch mode and try again.")
        result["timing_scope"] = "macOS WebUSB arrival cadence; no physical input timestamp"
        return result


def standby():
    import serial
    from serial.tools import list_ports

    image = ROOT / "diagnostics/gcu-r4k-standby.uf2"
    if not image.is_file():
        raise ValueError("Use the integrated kit containing the SRAM diagnostic.")
    current_ports = {entry.device for entry in list_ports.comports()}
    print("Keep USB connected. Enter BOOTSEL with SW15 and SW14, then release all buttons.")
    print("After the drive disappears, press HOME within 20 seconds or wait to test timeout.")
    copy_uf2(image, "SRAM-only standby diagnostic")
    deadline = time.monotonic() + 28
    while time.monotonic() < deadline:
        ports = [entry.device for entry in list_ports.comports()
                 if entry.vid == 0x2e8a and entry.pid == 0x000a and entry.device not in current_ports]
        if len(ports) > 1:
            raise ValueError("More than one new RP2040 serial interface appeared.")
        if ports:
            with serial.Serial(ports[0], 115200, timeout=0.5) as port:
                while time.monotonic() < deadline:
                    line = port.readline().decode("ascii", errors="ignore").strip()
                    if re.fullmatch(r"GCU-STANDBY reason=(home|home-held|timeout|power) "
                                    r"elapsed_ms=\d+ radio=0x[0-9a-f]{4}", line):
                        print(line)
                        port.write(b"q")
                        return
        time.sleep(0.2)
    raise ValueError("No diagnostic result. Power loss or an invalid PMIC reply triggers a return to stock. "
                     "Reconnect normally or use SW14. Check the rail and USB cable before retrying.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--standby", action="store_true", help="Run the USB-powered SRAM-only diagnostic")
    parser.add_argument("--sticks", action="store_true", help="Capture stick ranges instead of HOME")
    parser.add_argument("--seconds", type=float, default=10)
    parser.add_argument("--out", type=Path, help="New local JSON file for the snapshot")
    args = parser.parse_args()
    if not 1 <= args.seconds <= 300:
        parser.error("--seconds must be between 1 and 300")
    verify_kit()
    if args.standby:
        standby()
        return
    result = collect(args.seconds, args.sticks)
    blob = json.dumps(result, indent=2) + "\n"
    if args.out:
        fd = os.open(args.out, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w") as output:
            output.write(blob)
    print(blob, end="")
    if result["stream"]["usb_error"] is not None:
        sys.exit("USB stopped during the capture. The partial snapshot records the disconnect.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(str(error))
