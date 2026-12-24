#!/usr/bin/env python3
"""Closed-shell, SRAM-only GCU native wake advertisement diagnostic."""

import argparse
from hashlib import sha256
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryFile
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit", type=Path, required=True)
    parser.add_argument("--picotool", type=Path, required=True)
    parser.add_argument("--image", type=Path, required=True)
    parser.add_argument("--sha256", required=True)
    choice = parser.add_mutually_exclusive_group(required=True)
    choice.add_argument("--bond", type=Path, help="private own-GCU bond from USB enrollment")
    choice.add_argument("--mac-only", action="store_true", help="check SRAM boot and return without advertising")
    choice.add_argument("--wired-control", action="store_true", help="advertise to a synthetic host while the Mac scans")
    parser.add_argument("--native-app", type=Path, help="signed BLE Check executable for --wired-control")
    args = parser.parse_args()
    if args.wired_control != bool(args.native_app):
        parser.error("--wired-control requires --native-app; omit both for other modes")

    kit = args.kit.resolve(strict=True)
    image = args.image.resolve(strict=True)
    picotool = args.picotool.resolve(strict=True)
    native_app = args.native_app.resolve(strict=True) if args.native_app else None
    if sha256(image.read_bytes()).hexdigest() != args.sha256:
        sys.exit("SRAM image hash mismatch")
    sys.path.insert(0, str(kit / "tools"))
    import serial
    from serial.tools import list_ports
    import usb.core
    from calibration import COMMAND, READ_CONFIG, StockUSB, read_block
    from ch340.protocol_ch340 import usb_backend
    from diagnose import metadata
    from recover import uf2_span, verify

    verify(kit)
    first, end = uf2_span(image)
    if first != 0x20000000 or end > 0x20042000:
        sys.exit("Diagnostic UF2 contains an address outside RP2040 SRAM")
    backend = usb_backend()

    def snapshot():
        with StockUSB(("GCU 1",)) as pad:
            info = metadata(pad)
            cfg = read_block(pad, READ_CONFIG, 0)
            if len(cfg) != 64 or cfg[0] != 0x14 or cfg[2] & 1 or not any(cfg[2:8]):
                raise ValueError("GCU identity block is not the expected R4K format")
            own = bytearray(cfg[2:8])
            own[5] = (own[5] + 2) & 0xFF
            calibration = tuple(sha256(read_block(pad, READ_CONFIG, b)).digest() for b in (2, 4, 5))
            return info, (pad.device.bus, pad.device.port_numbers), bytes(own), calibration

    before, topology, own, calibration = snapshot()
    if (before["rp2040"], before["esp32"]) != (1798035900, "0xB005"):
        sys.exit("Diagnostic is qualified for the installed 1798035900 / 0xB005 pair")
    if not topology[1]:
        sys.exit("Connect the GCU through a direct USB data cable")
    if args.bond:
        bond_path = args.bond.resolve(strict=True)
        if not bond_path.is_relative_to(kit.parent) or bond_path.is_relative_to(kit):
            sys.exit("Use the private own-GCU bond in GCU-R4K-Local outside the kit")
        if bond_path.stat().st_mode & 0o077:
            sys.exit("The private bond must be owner-only (mode 0600)")
        bond = bond_path.read_bytes()
        if len(bond) != 28 or bond[:6] != own or bond[6:12] in (bytes(6), bytes([0xFF]) * 6) or \
                bond[12:] in (bytes(16), bytes([0xFF]) * 16):
            sys.exit("The private bond does not match this GCU and its expected format")
        host = bond[6:12]
        del bond
    else:
        host = bytes.fromhex("020000000001") # Synthetic host for the Mac-only and wired-control modes.

    ports_before = {p.device for p in list_ports.comports()}

    def find_rom():
        devices = [d for d in usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=3,
                                            backend=backend)
                   if (d.bus, d.port_numbers) == topology]
        return devices[0] if len(devices) == 1 else None

    print("Verified installed pair, calibration, diagnostic identity and SRAM-only image.", flush=True)
    with StockUSB(("GCU 1",)) as pad:
        if (pad.device.bus, pad.device.port_numbers) != topology:
            sys.exit("GCU changed USB ports during preflight")
        try:
            pad.write(bytes((COMMAND, 0, 10)))
        except usb.core.USBError:
            pass # The accepted reset may detach USB before its reply.
    deadline = time.monotonic() + 10
    while (rom := find_rom()) is None and time.monotonic() < deadline:
        time.sleep(0.1)
    if rom is None:
        raise TimeoutError("RP2040 ROM did not appear at the GCU port")
    subprocess.run([str(picotool), "load", "-v", "-x", str(image), "--vid", "0x2e8a",
                    "--pid", "0x0003", "--bus", str(rom.bus), "--address", str(rom.address)],
                   check=True, timeout=15)

    result = None
    ready = False
    host_sent = False
    detached = False
    location = None
    scan_process = None
    scan_log = None
    scan_status = None
    try:
        deadline = time.monotonic() + (190 if args.bond else 50)
        while time.monotonic() < deadline and result is None:
            ports = [p for p in list_ports.comports()
                     if (p.vid, p.pid) == (0x2E8A, 0x000A) and p.device not in ports_before
                     and (location is None or p.location == location)]
            if len(ports) > 1:
                raise ValueError("More than one new SRAM diagnostic serial device appeared")
            if not ports:
                if ready:
                    detached = True
                time.sleep(0.1)
                continue
            location = ports[0].location
            try:
                with serial.Serial(ports[0].device, 115200, timeout=0.3) as port:
                    while time.monotonic() < deadline:
                        line = port.readline().decode("ascii", errors="replace").strip()
                        if line.startswith("GCU-WAKE "):
                            print(line, flush=True)
                        if line == "GCU-WAKE host-address-requested" and not host_sent:
                            port.write(host.hex().encode("ascii"))
                            port.flush()
                            host_sent = True
                        if line.startswith("GCU-WAKE ready ") and not ready:
                            ready = True
                            if args.mac_only:
                                port.write(b"q")
                                port.flush()
                            elif args.wired_control:
                                scan_log = TemporaryFile()
                                scan_process = subprocess.Popen([str(native_app), "--native-wake-scan", host.hex()],
                                                                stdout=scan_log, stderr=subprocess.STDOUT)
                                scan_deadline = time.monotonic() + 6
                                while time.monotonic() < scan_deadline and scan_process.poll() is None:
                                    if b"GCU-BLE scanning for isolated native wake beacon" in \
                                            os.pread(scan_log.fileno(), 4096, 0):
                                        break
                                    time.sleep(0.05)
                                else:
                                    raise ValueError("The signed Mac Bluetooth scanner did not start")
                                port.write(b"w")
                                port.flush()
                            else:
                                print("SRAM wake diagnostic ready. With the Switch 2 asleep, unplug the GCU from the Mac, wait two seconds, press HOME once, wait fifteen seconds, then reconnect to this Mac port.", flush=True)
                        if line.startswith("GCU-WAKE reason="):
                            result = line.split(maxsplit=2)[1].removeprefix("reason=")
                            port.write(b"q")
                            port.flush()
                            time.sleep(0.3)
                            break
            except (serial.SerialException, OSError):
                if not ready or (args.mac_only and not result):
                    raise
                detached = True
                time.sleep(0.1)
            if ready and args.bond and not detached and time.monotonic() >= deadline - 120:
                raise TimeoutError("USB cable did not detach for the wake trial")
        if result is None:
            raise TimeoutError("No SRAM wake result was returned; reconnect the GCU to the Mac")
    finally:
        if scan_process is not None:
            try:
                scan_status = scan_process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                scan_process.terminate()
                scan_status = scan_process.wait(timeout=2)
            transcript = os.pread(scan_log.fileno(), 4096, 0).decode("utf-8", errors="replace")
            for line in transcript.splitlines():
                if line.startswith("GCU-BLE "):
                    print(line, flush=True)
            scan_log.close()
        if (rom := find_rom()) is not None:
            subprocess.run([str(picotool), "reboot", "-a", "--vid", "0x2e8a", "--pid", "0x0003",
                            "--bus", str(rom.bus), "--address", str(rom.address)],
                           check=True, timeout=8)
        deadline = time.monotonic() + 70
        while time.monotonic() < deadline:
            try:
                after, after_topology, after_own, after_calibration = snapshot()
            except (ValueError, usb.core.USBError):
                time.sleep(0.3)
                continue
            if (after, after_topology, after_own, after_calibration) != \
                    (before, topology, own, calibration):
                raise ValueError("Installed firmware, identity or calibration changed")
            print("Installed firmware and calibration match after SRAM return.", flush=True)
            break
        else:
            raise TimeoutError("Installed firmware could not be verified after the wake diagnostic")
    if args.mac_only and result != "mac-only":
        raise ValueError(f"Expected the Mac-only return, got {result}")
    if args.wired_control and (result != "advertised-wired" or scan_status != 0):
        raise ValueError(f"The wired wake beacon control did not pass: result={result}, scan={scan_status}")
    if args.bond and result != "advertised":
        raise ValueError(f"Wake advertisement did not complete: {result}")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        sys.exit(f"Diagnostic stopped: {error}")
