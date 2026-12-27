#!/usr/bin/env python3
"""Run a verified, SRAM-only R4K diagnostic through closed-shell software BOOTSEL."""

import argparse
from contextlib import ExitStack
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryFile
import time

QUALIFIED_PAIRS = frozenset({(1798035900, "0xB005"),
                             (1798120004, "0xB005"),
                             (1798360006, "0xB005")})


def qualified_installed_pair(metadata):
    return (metadata.get("rp2040"), metadata.get("esp32")) in QUALIFIED_PAIRS


def finish_mac_scan(process, log):
    try:
        process.wait(timeout=1)
    except subprocess.TimeoutExpired:
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
    transcript = os.pread(log.fileno(), 4096, 0).decode("utf-8", errors="replace")
    for line in transcript.splitlines():
        if line.startswith("GCU-BLE "):
            print(line, flush=True)


def start_mac_scan(executable, resources):
    log = resources.enter_context(TemporaryFile())
    process = subprocess.Popen([executable, "--interval-bench"], stdout=log, stderr=subprocess.STDOUT)
    resources.callback(finish_mac_scan, process, log)
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline and process.poll() is None:
        if b"GCU-BLE scanning for the isolated interval diagnostic" in os.pread(log.fileno(), 4096, 0):
            return
        time.sleep(0.05)
    raise ValueError("The Mac did not start the isolated BLE scan. The GCU remains in normal firmware.")


def main(resources):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit", type=Path, required=True, help="extracted integrated kit")
    parser.add_argument("--picotool", type=Path, required=True, help="USB-enabled Raspberry Pi picotool")
    parser.add_argument("--image", type=Path, required=True, help="verified GCU standby diagnostic UF2")
    parser.add_argument("--sha256", required=True, help="diagnostic hash from the build or evidence")
    parser.add_argument("--expect", help="required diagnostic exit")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--battery", choices=("reference", "unplug"), help="arm the battery trial")
    mode.add_argument("--classic-app", type=Path, help="signed BLE Check app executable for the dual-link trial")
    parser.add_argument("--classic-after-ble", action="store_true", help="verify a fresh Classic link after BLE ends")
    parser.add_argument("--expect-classic-direction", choices=("outgoing", "incoming"),
                        help="require the specified direction in the post-BLE trial")
    args = parser.parse_args()
    if args.classic_after_ble and not args.classic_app:
        parser.error("--classic-after-ble requires --classic-app")
    if args.expect_classic_direction and not args.classic_after_ble:
        parser.error("--expect-classic-direction requires --classic-after-ble")
    picotool = args.picotool.resolve(strict=True)
    image = args.image.resolve(strict=True)
    if hashlib.sha256(image.read_bytes()).hexdigest() != args.sha256:
        sys.exit("The diagnostic image does not match its expected SHA-256.")
    classic_app = args.classic_app.resolve(strict=True) if args.classic_app else None
    if classic_app:
        adapter = subprocess.check_output([classic_app, "--classic-adapter"], timeout=5, text=True).strip()
        adapter = re.sub("[:-]", "", adapter).lower()
        if not re.fullmatch(r"[0-9a-f]{12}", adapter) or adapter in ("000000000000", "ffffffffffff"):
            sys.exit("The Mac did not report a valid local Classic adapter address.")

    # Use the intact kit's pinned device protocols and USB dependencies.
    sys.path.insert(0, str(args.kit.resolve(strict=True) / "tools"))
    import serial
    from serial.tools import list_ports
    import usb.core
    from calibration import COMMAND, READ_CONFIG, StockUSB, read_block
    from ch340.protocol_ch340 import usb_backend
    from diagnose import metadata
    from recover import uf2_span, verify

    verify(args.kit)
    first, end = uf2_span(image)
    if first != 0x20000000 or not first < end <= 0x20042000:
        sys.exit("The UF2 must target RP2040 SRAM starting at 0x20000000.")
    print(f"Verified RAM diagnostic {first:#010x}–{end:#010x} (end exclusive).", flush=True)
    backend = usb_backend()

    def roms():
        return list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=3, backend=backend))

    def snapshot():
        with StockUSB(("GCU 1",)) as pad:
            return (metadata(pad), (pad.device.bus, pad.device.port_numbers),
                    tuple(read_block(pad, READ_CONFIG, block) for block in (2, 4, 5)))

    before, topology, calibration = snapshot()
    if not qualified_installed_pair(before):
        sys.exit("This preflight requires a verified 1798035900, 1798120004 or 1798360006 RP2040 "
                 "with ESP32 0xB005; no diagnostic was loaded.")
    if not topology[1] or roms():
        sys.exit("Use a direct data cable and unplug other boards in RP2040 BOOTSEL.")
    if classic_app:
        start_mac_scan(classic_app, resources)
    ports_before = {entry.device for entry in list_ports.comports()}
    result = None
    classic_process = None
    dual_link_verified = False
    classic_handoff_verified = False
    post_ble_direction = None
    ble_ended_before_page = False

    def attached_rom():
        devices = roms()
        return next((rom for rom in devices if len(devices) == 1
                     and (rom.bus, rom.port_numbers) == topology), None)

    def select(rom):
        return ["--vid", "0x2e8a", "--pid", "0x0003", "--bus", str(rom.bus),
                "--address", str(rom.address)]

    try:
        with StockUSB(("GCU 1",)) as pad:
            if (pad.device.bus, pad.device.port_numbers) != topology:
                raise ValueError("The controller changed USB ports during preflight.")
            try:
                # GAMEPAD_CMD_RESET_TO_ROM_BOOTLOADER in the installed pair.
                pad.write(bytes((COMMAND, 0, 10)))
            except usb.core.USBError:
                pass  # The USB transfer can detach as the reboot is accepted.
        deadline = time.monotonic() + 10
        while (rom := attached_rom()) is None and time.monotonic() < deadline:
            time.sleep(0.1)
        if rom is None:
            raise ValueError("The RP2040 ROM did not appear at the controller's USB port.")

        subprocess.run([picotool, "load", "-v", "-x", image, *select(rom)], check=True, timeout=12)
        started = time.monotonic()
        deadline = started + 45
        location = None
        armed = False
        unplug_requested = False
        while time.monotonic() < deadline:
            ports = [entry for entry in list_ports.comports()
                     if (entry.vid, entry.pid) == (0x2E8A, 0x000A)
                     and entry.device not in ports_before
                     and (location is None or entry.location == location)]
            if len(ports) > 1:
                raise ValueError("More than one new diagnostic serial device appeared.")
            if not ports:
                if unplug_requested:
                    try:
                        snapshot()
                    except (usb.core.USBError, ValueError):
                        pass
                    else:
                        raise ValueError("The installed application returned before USB could read the battery result.")
                time.sleep(0.1)
                continue
            location = ports[0].location

            try:
                with serial.Serial(ports[0].device, 115200, timeout=0.3) as port:
                    while time.monotonic() < deadline:
                        line = port.readline().decode("ascii", errors="replace").strip()
                        if line.startswith(("GCU-STANDBY", "GCU-HCI")):
                            print(f"{time.monotonic() - started:.3f}s {line}", flush=True)
                        if line.startswith("GCU-STANDBY battery-ready ") and args.battery and not armed:
                            port.write(b"r" if args.battery == "reference" else b"b")
                            port.flush()
                            armed = True
                        if line == "GCU-STANDBY battery-unplug-now" and args.battery == "unplug":
                            unplug_requested = True
                            print("Unplug USB now. Wait two seconds, press HOME once, then wait one second and reconnect.", flush=True)
                        if line == "GCU-HCI classic_peer_requested" and classic_app:
                            port.write(adapter.encode("ascii"))
                            port.flush()
                        match = re.fullmatch(r"GCU-HCI classic_page_target=(02-00-00-00-[0-9a-f]{2}-[0-9a-f]{2})", line)
                        if match and classic_app and classic_process is None:
                            classic_process = subprocess.Popen([classic_app, "--classic-page", match[1]])
                        dual_status = re.fullmatch(
                            r"GCU-HCI classic_accept_status=0 dual_links=1 "
                            r"ble_att_with_classic_link=([01]) ble_update_with_classic_link=([01])", line)
                        if dual_status:
                            dual_link_verified = "1" in dual_status.groups()
                        if re.fullmatch(r"GCU-HCI ble_disconnected_before_classic_echo=1 classic_l2cap_reply=0x0[19] classic_link_retained=1", line):
                            classic_handoff_verified = True
                        if line == "GCU-HCI ble_ended_before_classic_page":
                            ble_ended_before_page = True
                        post_ble = re.fullmatch(
                            r"GCU-HCI post_ble_classic_direction=(outgoing|incoming) ready_us=(\d+) peer_reply_us=(\d+) "
                            r"echo=0x0[19] radio_restarts=0", line)
                        if post_ble and ble_ended_before_page and int(post_ble[2]) <= int(post_ble[3]):
                            post_ble_direction = post_ble[1]
                        if line.startswith("GCU-STANDBY reason="):
                            result = line.split(maxsplit=2)[1].removeprefix("reason=")
                            port.write(b"q")
                            port.flush()
                            time.sleep(0.35)
                            break
            except (serial.SerialException, OSError):
                if result is not None:
                    break  # The bounded result window can end before the final acknowledgement.
                if not unplug_requested:
                    raise
                time.sleep(0.1)
            if result is not None:
                break
        else:
            raise ValueError("The diagnostic did not report a result.")
    finally:
        if (rom := attached_rom()) is not None:
            subprocess.run([picotool, "reboot", "-a", *select(rom)], check=True, timeout=8)
        deadline = time.monotonic() + 65
        while time.monotonic() < deadline:
            try:
                after, actual_port, actual_calibration = snapshot()
            except (usb.core.USBError, ValueError):
                time.sleep(0.3)
                continue
            if (before, topology, calibration) != (after, actual_port, actual_calibration):
                raise ValueError("Firmware readback, calibration or USB port changed.")
            print("Normal application verified with identical versions and calibration.")
            break
        else:
            raise ValueError("The installed application could not be verified after the diagnostic.")
        if classic_process is not None:
            try:
                classic_process.wait(timeout=8)
            except subprocess.TimeoutExpired:
                classic_process.kill()
                classic_process.wait()
    if args.expect and result != args.expect:
        raise ValueError(f"Expected {args.expect} exit. The diagnostic reported {result}.")
    if args.classic_after_ble:
        if post_ble_direction is None:
            raise ValueError("A new Classic link and peer response after BLE ended could not be verified.")
        if args.expect_classic_direction and post_ble_direction != args.expect_classic_direction:
            raise ValueError(f"Expected a {args.expect_classic_direction} page. Observed {post_ble_direction}.")
        if post_ble_direction == "outgoing":
            return
        if classic_process is None or classic_process.returncode != 0:
            raise ValueError("The Mac did not complete the unpaired incoming-page control.")
        return
    if classic_app and not dual_link_verified:
        raise ValueError("The two live links and a BLE response during coexistence could not be verified.")
    if classic_app and not classic_handoff_verified:
        raise ValueError("The Classic link did not confirm a response after BLE disconnected.")
    if classic_app and (classic_process is None or classic_process.returncode != 0):
        raise ValueError("The Mac Classic helper could not complete the unpaired page attempt.")


if __name__ == "__main__":
    try:
        with ExitStack() as resources:
            main(resources)
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
