#!/usr/bin/env python3
"""Read-only, recovery-aware plan for a pinned GCU-R4K firmware-pair transition.

This planner has no USB write or flash code. It validates the exact local bundle
before presenting an ordered plan for a future owner-authorized installer.
"""

import argparse
import importlib.util
import json
from pathlib import Path
import sys


def load_preflight():
    path = Path(__file__).with_name("gcu-release-preflight.py")
    spec = importlib.util.spec_from_file_location("gcu_release_preflight", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def image_hashes(pair):
    return (pair["rp2040"]["image"]["sha256"],
            tuple(part["image"]["sha256"] for part in pair["esp32"]["segments"]))


def transition_plan(manifest, source_name, target_name):
    pairs = {pair["name"]: pair for pair in manifest["pairs"]}
    if source_name not in pairs or target_name not in pairs:
        raise ValueError("Both source and target must name a verified compatibility pair")
    source, target = pairs[source_name], pairs[target_name]
    if "hosts-v1" in source.get("optional_records", []) or \
            "hosts-v1" in target.get("optional_records", []):
        raise ValueError("Host database backup/restore is not qualified; no firmware transition is allowed")
    old_rp, old_radio = image_hashes(source)
    new_rp, new_radio = image_hashes(target)
    radio_changed = old_radio != new_radio
    rp_changed = old_rp != new_rp
    on_failure = []
    steps = [
        {"stage": "identify", "action": "Read hardware identity and both running versions; require the selected source pair"},
        {"stage": "backup", "action": "Make and verify a fresh private copy of all nine configuration blocks"
         + (" and declared optional RGB/turbo/sequence records" if source.get("optional_records") else "")},
        {"stage": "recovery", "action": "Double-read and privately save the RP2040 top 64 KiB through BOOTSEL ROM, verify both application-independent ROM routes without a flash write, then return to normal mode"},
    ]
    if radio_changed:
        steps.extend([
            {"stage": "esp32-rom", "action": "Enter and identify the ESP32 ROM using the RAM-only RP2040 helper"},
            {"stage": "esp32-write", "action": "Owner-authorized write of the three pinned radio segments; verify flash readback"},
        ])
        on_failure.append({"after": "esp32-write",
                           "action": "Stop. Use the independently verified ESP32 ROM path to restore the source radio image; then verify the source RP2040 and radio versions before retrying."})
    if rp_changed:
        steps.extend([
            {"stage": "rp2040-rom", "action": "Identify same-port RP2040 BOOTSEL ROM and RPI-RP2 volume"},
            {"stage": "rp2040-write", "action": "Owner-authorized copy of the pinned target UF2; confirm ROM detaches"},
        ])
        on_failure.append({"after": "rp2040-write",
                           "action": "Stop. Restore the source RP2040 UF2 through immutable BOOTSEL ROM; if the radio was already changed, restore its source image through ESP32 ROM too, then verify the complete source pair."})
    steps.extend([
        {"stage": "versions", "action": "Read both running versions and require the exact target pair"},
        {"stage": "configuration", "action": "Read all nine blocks and compare with the fresh private backup"},
        {"stage": "acceptance", "action": "Verify manufacturer configuration, gameplay modes, battery, wake and reconnection on hardware"},
    ])
    return {"schema": 1, "hardware": manifest["hardware"], "from": source_name,
            "to": target_name, "radio_write_required": radio_changed,
            "rp2040_write_required": rp_changed,
            "source_optional_records": source.get("optional_records", []),
            "target_optional_records": target.get("optional_records", []), "steps": steps,
            "on_failure": on_failure,
            "automatic_execution_available": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--from-pair", required=True)
    parser.add_argument("--to-pair", required=True)
    args = parser.parse_args()
    preflight = load_preflight()
    root = args.package_root.resolve()
    preflight.require(root.is_dir() and not args.package_root.is_symlink(),
                      "Package root is missing or is a symlink")
    preflight.require(args.manifest.is_file() and not args.manifest.is_symlink(),
                      "Manifest is missing or is a symlink")
    manifest = json.loads(args.manifest.read_text())
    preflight.verify_manifest(root, manifest)
    print(json.dumps(transition_plan(manifest, args.from_pair, args.to_pair), indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"Release plan stopped: {error}")
