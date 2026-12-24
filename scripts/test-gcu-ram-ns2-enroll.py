#!/usr/bin/env python3
"""Closed-shell, SRAM-only GCU native USB enrollment diagnostic."""

import argparse
from hashlib import sha256
import os
from pathlib import Path
import subprocess
import sys
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit", type=Path, required=True)
    parser.add_argument("--picotool", type=Path, required=True)
    parser.add_argument("--image", type=Path, required=True)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--bond-output", type=Path, help="owner-only output for this GCU's new bond")
    parser.add_argument("--pair", action="store_true", help="wait for a Switch 2 USB pairing trial")
    args = parser.parse_args()
    if args.pair != bool(args.bond_output):
        parser.error("--pair requires --bond-output; omit both for a Mac-only check")

    kit = args.kit.resolve(strict=True)
    image = args.image.resolve(strict=True)
    picotool = args.picotool.resolve(strict=True)
    output = args.bond_output.resolve() if args.bond_output else None
    if output and (not output.is_relative_to(kit.parent) or output.is_relative_to(kit)):
        sys.exit("Keep the private bond under the ignored GCU-R4K-Local folder, outside the kit")
    if output and output.exists():
        sys.exit("The private bond output already exists; choose a new local filename")
    if sha256(image.read_bytes()).hexdigest() != args.sha256:
        sys.exit("SRAM image hash mismatch")
    sys.path.insert(0, str(kit / "tools"))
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

    def stock_snapshot():
        with StockUSB(("GCU 1",)) as pad:
            info = metadata(pad)
            cfg = read_block(pad, READ_CONFIG, 0)
            if len(cfg) != 64 or cfg[0] != 0x14 or cfg[2] & 1 or not any(cfg[2:8]):
                raise ValueError("GCU identity block is not the expected R4K format")
            cal = tuple(sha256(read_block(pad, READ_CONFIG, block)).digest()
                        for block in (2, 4, 5))
            mac = bytearray(cfg[2:8])
            mac[5] = (mac[5] + 2) & 0xFF
            return info, (pad.device.bus, pad.device.port_numbers), bytes(mac), cal

    before, topology, expected_mac, calibration = stock_snapshot()
    if (before["rp2040"], before["esp32"]) != (1798035900, "0xB005"):
        sys.exit("Diagnostic is qualified for the installed 1798035900 / 0xB005 pair")
    if not topology[1]:
        sys.exit("Connect the GCU through a direct USB data cable")

    def find_device(vid, pid):
        matches = [d for d in usb.core.find(find_all=True, idVendor=vid, idProduct=pid,
                                          backend=backend)
                   if (d.bus, d.port_numbers) == topology]
        return matches[0] if len(matches) == 1 else None

    def wait_device(vid, pid, seconds):
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            device = find_device(vid, pid)
            if device is not None:
                return device
            time.sleep(0.1)
        raise TimeoutError(f"Expected USB device {vid:04x}:{pid:04x} did not appear")

    def status(device):
        data = bytes(device.ctrl_transfer(0xC0, 0x7E, 0, 0, 36, timeout=1000))
        if len(data) != 36 or data[:4] != b"GCU2" or data[5:11] != expected_mac:
            raise ValueError("SRAM diagnostic did not present this GCU's native identity")
        return data

    def wait_status(seconds):
        deadline = time.monotonic() + seconds
        saw_native = False
        last_usb_error = None
        while time.monotonic() < deadline:
            device = find_device(0x057E, 0x2073)
            if device is not None:
                saw_native = True
                try:
                    return device, status(device)
                except usb.core.USBError as error:
                    last_usb_error = str(error) # The descriptor can precede configuration.
            time.sleep(0.1)
        raise TimeoutError(f"Native USB observed={saw_native}; last control error={last_usb_error}")

    print("Verified installed pair, calibration and SRAM-only image.", flush=True)
    with StockUSB(("GCU 1",)) as pad:
        if (pad.device.bus, pad.device.port_numbers) != topology:
            sys.exit("GCU changed USB ports during preflight")
        try:
            pad.write(bytes((COMMAND, 0, 10))) # Existing software BOOTSEL command
        except usb.core.USBError:
            pass # USB may detach during the accepted reset

    rom = wait_device(0x2E8A, 0x0003, 10)
    subprocess.run([str(picotool), "load", "-v", "-x", str(image),
                    "--vid", "0x2e8a", "--pid", "0x0003", "--bus", str(rom.bus),
                    "--address", str(rom.address)], check=True, timeout=15)
    try:
        native, first_status = wait_status(15)
    except Exception:
        native = find_device(0x057E, 0x2073)
        if native is not None:
            try:
                native.ctrl_transfer(0x40, 0x7F, 0, 0, b"", timeout=1000)
            except usb.core.USBError:
                pass
        raise
    print("SRAM native USB device appeared with the GCU's own mode address.", flush=True)
    if first_status[4]:
        raise ValueError("A fresh SRAM diagnostic unexpectedly contains a pairing")

    try:
        if args.pair:
            print("Connect the same cable to the awake Switch 2 for native USB pairing, then return it to the same Mac port within three minutes.", flush=True)
            print("The SRAM diagnostic times out and returns to installed firmware after four minutes.", flush=True)
            deadline = time.monotonic() + 210
            saw_detach = False
            while time.monotonic() < deadline:
                device = find_device(0x057E, 0x2073)
                if device is None:
                    saw_detach = True
                    if any(find_device(*identity) for identity in
                           ((0x057E, 0x2009), (0x2E8A, 0x10DD), (0x2E8A, 0x10C6))):
                        print("Installed firmware returned before a native pairing result was captured.", flush=True)
                        break
                elif saw_detach:
                    try:
                        result = status(device)
                    except usb.core.USBError:
                        time.sleep(0.2)
                        continue
                    stages = result[35]
                    seen = ", ".join(f"{name}={bool(stages & bit)}" for name, bit in
                                     (("address", 1), ("key", 2), ("confirm", 4), ("finalize", 8)))
                    print(f"USB pairing commands observed: {result[33]}; {seen}; reply failures={result[34]}; local finalize={bool(result[4])}.", flush=True)
                    host_mac = result[11:17]
                    key = result[17:33]
                    valid_bond = (result[4] and result[34] == 0 and result[35] == 0x0F
                                  and host_mac not in (bytes(6), bytes([0xFF]) * 6)
                                  and key not in (bytes(16), bytes([0xFF]) * 16))
                    if valid_bond:
                        output.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
                        fd = os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
                        with os.fdopen(fd, "wb") as secret:
                            secret.write(result[5:33]) # Own MAC, console MAC and new GCU key
                        print("Saved this GCU's new bond in the owner-only local output.", flush=True)
                    elif result[4]:
                        print("The reported bond failed integrity checks; no key was saved.", flush=True)
                    break
                time.sleep(0.2)
            else:
                print("No completed cable return observed. The SRAM timeout will restore the installed firmware.", flush=True)
    finally:
        native = find_device(0x057E, 0x2073)
        if native is not None:
            try:
                native.ctrl_transfer(0x40, 0x7F, 0, 0, b"", timeout=1000)
            except usb.core.USBError:
                pass # A successful quit can detach before the control request returns.

    # The four-minute SRAM timeout may fire after the three-minute cable window.
    # Keep observing long enough to verify that automatic fallback too.
    deadline = time.monotonic() + (50 if args.pair else 15)
    while True:
        try:
            after, after_topology, _, after_calibration = stock_snapshot()
            break
        except (ValueError, usb.core.USBError):
            if time.monotonic() >= deadline:
                raise
            time.sleep(0.3)
    if after_topology != topology or after != before or after_calibration != calibration:
        raise ValueError("Installed firmware, USB port or calibration changed after SRAM return")
    print("Installed firmware and all three calibration blocks match after SRAM return.", flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        sys.exit(f"Diagnostic stopped: {error}")
