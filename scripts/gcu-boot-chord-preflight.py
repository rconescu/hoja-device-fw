#!/usr/bin/env python3
"""Read-only, closed-case check of the GCU's external ZL+Plus updater chord.

This tests an application-dependent fallback when normal WebUSB commands are
unavailable. It never sends an erase or application-write command. It cannot
recover an application that fails before the boot-input scan.
"""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
import time


PAIR = "wake-repair-1798360006-b005"
BOOT_SHA256 = "ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48"


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def inspect_updater(link, updater):
    """Read protected regions twice, then request a normal reboot in all cases."""
    try:
        boot = link.read(0, updater.BOOT_SIZE)
        top = link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET)
        if hashlib.sha256(boot).hexdigest() != BOOT_SHA256 or \
                len(top) != 0x10000 or \
                link.read(0, updater.BOOT_SIZE) != boot or \
                link.read(updater.TOP_OFFSET, updater.FLASH_SIZE - updater.TOP_OFFSET) != top:
            raise ValueError("HOJA updater protected flash differs or changed during readback")
    finally:
        try:
            link.reboot()
        finally:
            link.close()


def wait_normal(preflight, root, manifest, seconds=30):
    end = time.monotonic() + seconds
    while True:
        try:
            return preflight.read_device_snapshot(root, manifest, PAIR)
        except ValueError as error:
            if not str(error).startswith("Connect exactly one matching GCU-R4K") or \
                    time.monotonic() >= end:
                raise
            time.sleep(0.25)


def complete_probe(link, updater, preflight, root, manifest, before):
    try:
        inspect_updater(link, updater)
    finally:
        try:
            after = wait_normal(preflight, root, manifest)
        except (OSError, ValueError) as error:
            raise ValueError("Normal USB return was not confirmed. Keep the case closed; "
                             "check power, cable and application state") from error
        if after != before:
            raise ValueError("Normal firmware or configuration changed after the no-write probe")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("plan", "probe"))
    parser.add_argument("--root", type=Path, required=True,
                        help="Owner-local folder containing the checked release and recovery kit")
    parser.add_argument("--manifest", type=Path, required=True,
                        help="Compatibility manifest for installed 1798360006 / 0xB005")
    args = parser.parse_args()
    root = args.root.resolve()
    manifest_path = args.manifest.resolve()
    if not root.is_dir() or args.root.is_symlink() or not manifest_path.is_file() or \
            args.manifest.is_symlink() or not manifest_path.is_relative_to(root):
        raise ValueError("Expected a regular owner-local package and manifest")
    preflight = load(Path(__file__).with_name("gcu-release-preflight.py"), "gcu_chord_preflight")
    manifest = json.loads(manifest_path.read_text())
    preflight.verify_manifest(root, manifest)
    pair = next((entry for entry in manifest["pairs"] if entry["name"] == PAIR), None)
    if pair is None or pair["rp2040"]["version"] != 1798360006 or \
            pair["esp32"]["version"] != "0xB005":
        raise ValueError("Manifest does not identify the protected installed pair")
    print("Verified owner package and installed pair. No flash write is available in this tool.")
    if args.action == "plan":
        print("Probe: read normal USB, enter the HOJA updater with physical L shoulder + Plus "
              "on USB startup, read its protected flash twice, reboot, verify normal USB. "
              "The case stays closed.")
        return

    kit = preflight.safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))
    from calibration import StockUSB
    from ch340.protocol_ch340 import usb_backend
    updater = load(Path(__file__).with_name("gcu-closed-shell-install.py"), "gcu_chord_updater")
    before = wait_normal(preflight, root, manifest)
    with StockUSB(("GCU 1",)) as pad:
        topology = pad.device.bus, tuple(pad.device.port_numbers or ())
    if not topology[1]:
        raise ValueError("Use a direct USB data cable on one Mac port")
    print("After starting the USB watch, unplug USB and hold the external GCU "
          "Power button until its Power LED is dark. Release Power. A cable "
          "unplug alone can leave the battery-powered controller running, "
          "so the startup chord would not be sampled. Then hold "
          "the physical L shoulder (firmware ZL/LB) and Plus while reconnecting "
          "to the same Mac port. Keep both "
          "held until this tool detects GCU 1 Update. Keep the case closed.")
    if input("Type WATCH to start a 60-second USB watch; anything else cancels: ").strip() != "WATCH":
        raise ValueError("Canceled without changing the controller")
    try:
        device = updater.wait_device(usb_backend(), topology, timeout=60)
    except ValueError as error:
        raise ValueError("HOJA updater was not seen on the same port. Keep the case closed; "
                         "turn the controller off and reconnect normally holding A") from error
    print("GCU 1 Update detected. Release L shoulder and Plus.", flush=True)
    if input("After releasing both buttons, type RELEASED to allow the "
             "non-writing flash read and normal reboot: ").strip() != "RELEASED":
        raise ValueError("Updater remains active. Keep the case closed; release both "
                         "buttons and use the updater software reboot or external Power")
    complete_probe(updater.HojaLink(device), updater, preflight, root, manifest, before)
    print("External-button updater entry, protected flash readback and normal return passed. "
          "Firmware versions and all nine configuration blocks match.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"Closed-case chord preflight stopped: {error}")
