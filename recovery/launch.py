#!/usr/bin/env python3
"""Guided GCU-R4K recovery from a portable, verified kit."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time

from calibration import BLOCKS, StockUSB, check_firmware, load_backup, read_block, restore, READ_STATIC
from recover import ROOT, verify
from ch340.protocol_ch340 import devices, usb_backend

VOLUME = Path("/Volumes/RPI-RP2")
ROM_DEVICE = 0x0003
BACKUP = ROOT.parent / "Private Calibration"


def check_volume(volume):
    if volume.is_symlink() or not volume.is_mount():
        raise ValueError("Bring up the RPI-RP2 drive using SW15 and SW14 first.")
    info = (volume / "INFO_UF2.TXT").read_text().splitlines()
    if not any(line.strip() == "Board-ID: RPI-RP2" for line in info):
        raise ValueError("This drive did not report the expected immutable RP2040 bootloader.")
    import usb.core

    devices = list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=ROM_DEVICE,
                                 backend=usb_backend()))
    if len(devices) != 1:
        raise ValueError("Connect exactly one RP2040 ROM device. Unplug other devices in BOOTSEL.")
    print("RP2040 ROM and RPI-RP2 drive detected. Confirm the board is your GCU-R4K.")


def confirm(prompt):
    if input(prompt + " Type YES to continue. ").strip() != "YES":
        raise ValueError("Canceled before writing.")


def copy_uf2(image, description):
    verify_kit()
    check_volume(VOLUME)
    confirm(f"Copy the verified {description} to the GCU-R4K?")
    check_volume(VOLUME)
    with image.open("rb") as source, (VOLUME / image.name).open("xb", buffering=0) as target:
        while chunk := source.read(4096):
            if target.write(chunk) != len(chunk):
                raise OSError("The RP2040 ROM did not accept the entire UF2 transfer.")
        try:
            os.fsync(target.fileno())
        except OSError:
            # ROM may detach after receiving the last UF2 block. Require the next stage to confirm it.
            if VOLUME.is_mount():
                raise
    for _ in range(30):
        if not VOLUME.is_mount():
            break
        time.sleep(0.25)
    else:
        raise ValueError("RPI-RP2 stayed mounted. Check the cable and retry or use Finder.")
    print("RPI-RP2 detached. Use the next USB identification step to verify the transition.")


def radio_port():
    from serial.tools import list_ports

    ports = [entry.device for entry in list_ports.comports()
             if entry.vid == 0x1A86 and entry.pid in (0x7522, 0x7523)]
    if len(ports) == 1:
        return ports[0]
    if ports or len(devices()) != 1:
        raise ValueError("Connect the GCU-R4K ROM interface and unplug other CH340 adapters.")
    print("Using the onboard CH340 directly over USB.")
    return "usb"


def run_radio():
    port = radio_port()
    radio(port, "--probe")
    confirm("Restore original ESP32 baseband 0xA02C to the probed GCU-R4K?")
    radio(port, "--write")
    print("All three radio flash regions verified. Follow the guide to enter RPI-RP2 again.")


def load_verified_backup(directory):
    expected_names = {f"{name}.bin" for name in BLOCKS}
    verified_names = set()
    for line in (directory / "SHA256SUMS").read_text().splitlines():
        expected, name = line.split("  ", 1)
        if name not in expected_names or name in verified_names:
            raise ValueError("Invalid private calibration checksum list.")
        path = directory / name
        if path.is_symlink() or hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise ValueError(f"Private calibration archive integrity check failed for {name}.")
        verified_names.add(name)
    if verified_names != expected_names:
        raise ValueError("Private calibration checksum list is incomplete.")
    return load_backup(directory)


def original_status():
    with StockUSB() as usb:
        check_firmware(usb)
        print("Verified original RP2040 firmware 1752900969.")
        radio = int.from_bytes(read_block(usb, READ_STATIC, 6, 5)[:2], "little")
        if radio in (0, 0xFFFF):
            # The first stock query after a ROM session can find the ESP32
            # still in its loader. The stock query holds EN low when it exits.
            time.sleep(0.1)
            radio = int.from_bytes(read_block(usb, READ_STATIC, 6, 5)[:2], "little")
        if radio != 0xA02C:
            raise ValueError(f"Wireless module reports 0x{radio:04X}. Expected original 0xA02C.")
        print("Verified original ESP32 baseband 0xA02C.")


def candidate_status(expected):
    with StockUSB(("GCU 1",)) as usb:
        device = read_block(usb, READ_STATIC, 0, 802)
        if device[:16].split(b"\0", 1)[0] != b"GCU 1" or int.from_bytes(device[704:708], "little") != expected:
            raise ValueError(f"Installed controller did not report candidate build {expected}.")
        radio_version = int.from_bytes(read_block(usb, READ_STATIC, 6, 63)[25:27], "little")
        if radio_version != 0xB005:
            raise ValueError(f"Wireless module reports 0x{radio_version:04X}. Expected 0xB005.")
        print(f"Verified installed RP2040 {expected} and ESP32 0xB005.")


def check_recovery_routes():
    original_status()
    load_verified_backup(BACKUP)
    print("Private calibration backup verified.")
    input("Hold SW15, tap SW14, and release SW15. Press Return when RPI-RP2 appears. ")
    input("Hold SW16 and press Return to prepare the RAM-only helper. Keep holding SW16 through the probe. ")
    copy_uf2(ROOT / "ram-recovery/gcu-r4k-radio-recovery.uf2", "RAM-only radio helper")
    port = radio_port()
    radio(port, "--probe")
    print("Both ROM recovery paths responded. Release SW16.")
    return port


def preflight():
    check_recovery_routes()
    input("Tap SW14 or reconnect normally, then press Return. ")
    original_status()
    calibration(False)
    print("Recovery preflight complete. No flash or settings writes were requested.")


def install_candidate():
    image = ROOT / "rp2040/gcu_1.uf2"
    if not image.is_file():
        raise ValueError("Open Recover.command in the integrated package to install the candidate.")
    version = json.loads((image.parent / "manifest.json").read_text())["fw_version"]
    port = check_recovery_routes()
    confirm(f"Install the pinned 0xB005 bridge for controller build {version}?")
    radio(port, "--write", "bridge")
    input("Hold SW15, tap SW14, and release SW15. Press Return when RPI-RP2 appears again. ")
    copy_uf2(image, f"RP2040 candidate build {version}")
    input("Reconnect with A held for wired Switch mode, close HHL Gamepad Config, then press Return. ")
    candidate_status(version)


def calibration(apply):
    values = load_verified_backup(BACKUP)
    with StockUSB() as usb:
        differences = restore(usb, values)
        if not differences:
            print("All three calibration blocks match your private backup.")
            return
        print("Different blocks: " + ", ".join(differences))
        if apply:
            confirm("Restore and save your original calibration?")
            restore(usb, values, apply=True)
            print("Calibration readback and save acknowledged. Reconnect and choose Compare calibration.")


def verify_kit():
    print(f"Verified {verify(ROOT)} recovery kit files.", flush=True)


def offline_self_test():
    import esptool
    import serial
    import usb

    assert esptool.__version__ == "4.14.0" and usb.__version__ == "1.3.1"
    assert serial.VERSION == "3.5"
    usb_backend()
    print("Bundled ESP32, serial and macOS USB dependencies load without network or hardware.")
    if BACKUP.is_dir():
        load_verified_backup(BACKUP)
        print("Local private calibration archive passed SHA-256 and format checks.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--verify-only", action="store_true", help="Validate the kit without USB access")
    mode.add_argument("--self-test", action="store_true", help="Load dependencies without enumerating USB")
    mode.add_argument("--preflight", action="store_true", help="Guide a recovery check without flash writes")
    mode.add_argument("--install-candidate", action="store_true", help="Guide a confirmed candidate install")
    options = parser.parse_args()
    verify_kit()
    if options.self_test:
        offline_self_test()
    if options.verify_only or options.self_test:
        return
    print("This launcher is for last-resort recovery when neither the normal firmware "
          "nor the USB updater boots. If either starts, keep the case closed and "
          "use the closed-case update/recovery workflow.")
    if input("If neither boots, type NONBOOTING to continue: ").strip() != "NONBOOTING":
        print("Stopped before any hardware-button instructions or device operations.")
        return
    if options.preflight:
        return preflight()
    if options.install_candidate:
        return install_candidate()
    actions = {
        "1": ("Verify RPI-RP2 ROM USB and drive", lambda: check_volume(VOLUME)),
        "2": ("Start the RAM-only radio helper (hold SW16)", lambda: copy_uf2(
            ROOT / "ram-recovery/gcu-r4k-radio-recovery.uf2", "RAM-only radio helper")),
        "3": ("Probe ESP32 ROM serial (no write)", lambda: radio(radio_port(), "--probe")),
        "4": ("Probe and restore original ESP32 baseband", run_radio),
        "5": ("Restore original RP2040 firmware", lambda: copy_uf2(
            ROOT / "gcu-r4k-installed-release/gcu_r4k.uf2", "original RP2040 firmware")),
        "6": ("Verify both original firmware versions", original_status),
        "7": ("Compare calibration", lambda: calibration(False)),
        "8": ("Restore calibration if different", lambda: calibration(True)),
        "9": ("Check both recovery routes without writing flash", preflight),
    }
    if (ROOT / "rp2040/gcu_1.uf2").is_file():
        actions["10"] = ("Install the integrated candidate after preflight", install_candidate)
    print("Read README.md for the recovery path for your situation.")
    while True:
        print()
        for key, (label, _) in actions.items():
            print(f"{key}. {label}")
        choice = input("Choose a step or press Return to exit. ").strip()
        if not choice:
            return
        if choice not in actions:
            continue
        try:
            actions[choice][1]()
        except (OSError, ValueError, subprocess.CalledProcessError) as error:
            print(f"Step stopped: {error}", file=sys.stderr)


def radio(port, option, channel="original"):
    # Run the same package guard, exact-port validation and digest checks as the CLI.
    subprocess.run([sys.executable, "-E", "-s", "-B", str(ROOT / "tools/recover.py"), "radio", channel,
                    port, option], check=True)


if __name__ == "__main__":
    try:
        main()
    except (EOFError, KeyboardInterrupt):
        sys.exit("Recovery launcher closed.")
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
