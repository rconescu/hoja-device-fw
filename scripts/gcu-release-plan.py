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


def transition_plan(manifest, source_name, target_name, *, reinstall=False):
    pairs = {pair["name"]: pair for pair in manifest["pairs"]}
    if source_name not in pairs or target_name not in pairs:
        raise ValueError("Both source and target must name a verified compatibility pair")
    if reinstall and source_name != target_name:
        raise ValueError("Reinstall requires the same verified source and target pair")
    source, target = pairs[source_name], pairs[target_name]
    target_count = load_preflight().record_id_count(target)
    if type(target_count) is not int or target_count not in (9, 10, 11):
        raise ValueError("Target record ID capacity is invalid")
    source_optional = source.get("optional_records", [])
    if ("sequence-v1" in source_optional and target_count < 11) or \
            ("turbo-v1" in source_optional and target_count < 10):
        raise ValueError("Target record ID capacity cannot preserve source optional records")
    old_rp, old_radio = image_hashes(source)
    new_rp, new_radio = image_hashes(target)
    radio_changed = old_radio != new_radio or reinstall
    rp_changed = old_rp != new_rp or reinstall
    source_has_hosts = "hosts-v1" in source_optional
    target_has_hosts = "hosts-v1" in target.get("optional_records", [])
    host_introduction_only = (not source_has_hosts and target_has_hosts and
                              not radio_changed and rp_changed and not reinstall and
                              target_count == 11)
    if (source_has_hosts or target_has_hosts) and not host_introduction_only:
        raise ValueError("Host database backup/restore is not qualified for this transition")
    on_failure = []
    steps = [
        {"stage": "identify", "action": "Read hardware identity and both running versions; require the selected source pair"},
        {"stage": "backup", "action": "Make and verify a fresh private copy of all nine configuration blocks"
         + (" and declared optional RGB/turbo/sequence records" if source.get("optional_records") else "")},
        {"stage": "recovery", "action": "Double-read and privately save the RP2040 top 64 KiB through software-entered BOOTSEL ROM; probe software-entered ESP32 ROM without a flash write and verify normal return. These routes depend on the running application; preserve separate nonbooting recovery evidence."
         + (" Reject any existing or torn host record before writing the application." if host_introduction_only else "")},
    ]
    if radio_changed:
        steps.extend([
            {"stage": "esp32-rom", "action": "Enter and identify ESP32 ROM through the working application's ALTFLASH USB command and onboard CH340"},
            {"stage": "esp32-write", "action": "Owner-authorized write of the three pinned radio segments; verify flash readback"},
        ])
        on_failure.append({"after": "esp32-write",
                           "action": "Stop. If the RP2040 still boots, use the closed-case ESP32 ROM path to restore the source radio image; then verify both source versions before retrying. Reserve independent hardware recovery for a nonbooting controller."})
    if rp_changed:
        steps.extend([
            {"stage": "rp2040-rom", "action": "Enter same-port HOJA USB updater through the working application; verify protected bootloader/private flash and the exact pinned target application"},
            {"stage": "rp2040-write", "action": "Owner-authorized application-slot write and complete readback; preserve bootloader and private flash"},
        ])
        on_failure.append({"after": "rp2040-write",
                           "action": "Stop. If the application still boots, use its closed-case updater or software-entered BOOTSEL ROM to restore the source RP2040 image; restore the radio source too if it changed. Reserve independent hardware recovery for a nonbooting controller, then verify the complete source pair."})
    steps.extend([
        {"stage": "versions", "action": "Read both running versions and require the exact target pair"},
        {"stage": "configuration", "action": "Read all nine blocks and compare with the fresh private backup; also compare optional settings supported by both firmware versions"},
        {"stage": "acceptance", "action": "Verify manufacturer configuration, gameplay modes, battery, wake and reconnection on hardware"},
    ])
    return {"schema": 1, "hardware": manifest["hardware"], "from": source_name,
            "to": target_name, "radio_write_required": radio_changed,
            "rp2040_write_required": rp_changed,
            "reinstall_requested": reinstall,
            "source_optional_records": source.get("optional_records", []),
            "target_optional_records": target.get("optional_records", []),
            "host_introduction_only": host_introduction_only,
            "target_record_id_count": target_count, "steps": steps,
            "on_failure": on_failure,
            "automatic_execution_available": False}


def interrupted_recovery_plan(manifest, source_name, target_name, stopped_stage, *, reinstall=False):
    """Review-only rollback map for a stopped transition; never resumes a write."""
    pairs = {pair["name"]: pair for pair in manifest["pairs"]}
    if source_name not in pairs or target_name not in pairs or \
            (source_name == target_name and not reinstall) or \
            (source_name != target_name and reinstall):
        raise ValueError("Select distinct pairs or explicitly request reinstall of one verified pair")
    source, target = pairs[source_name], pairs[target_name]
    source_rp, source_radio = image_hashes(source)
    target_rp, target_radio = image_hashes(target)
    radio_changed = source_radio != target_radio or reinstall
    rp_changed = source_rp != target_rp or reinstall
    stages = ["identify", "backup", "recovery"]
    if radio_changed:
        stages.extend(("esp32-rom", "esp32-consent", "esp32-write"))
    if rp_changed:
        stages.extend(("rp2040-rom", "rp2040-consent", "rp2040-write"))
    stages.extend(("versions", "configuration", "acceptance"))
    if stopped_stage not in stages:
        raise ValueError("The stopped stage is not in this pair transition")
    radio_at_risk = radio_changed and stages.index(stopped_stage) >= stages.index("esp32-write")
    rp_at_risk = rp_changed and stages.index(stopped_stage) >= stages.index("rp2040-write")
    steps = ["Verify every image and utility against the offline package and recovery-kit manifests.",
             "Keep the fresh private configuration and 64 KiB top-area backups; identify the same GCU-R4K and USB port."]
    if radio_at_risk:
        steps.append("With owner authorization, restore all three SOURCE ESP32 segments through the closed-case ROM path if the RP2040 boots; verify each digest. Independent hardware recovery is only for a nonbooting controller.")
    if rp_at_risk:
        steps.append("With owner authorization, restore the SOURCE RP2040 image through its closed-case updater or software-entered BOOTSEL ROM if the application boots. Independent hardware recovery is only for a nonbooting controller.")
    steps.append("Return to normal operation and require both SOURCE firmware versions and nine configuration blocks to match the private backup.")
    steps.append("If configuration differs, stop and use the separate private top-area restore procedure only after its physical ROM write gate has passed.")
    private_record_gate = "hosts-v1" in source.get("optional_records", []) or \
        "hosts-v1" in target.get("optional_records", [])
    return {"schema": 1, "hardware": "GCU-R4K", "from": source_name, "to": target_name,
            "reinstall_requested": reinstall,
            "stopped_stage": stopped_stage, "esp32_may_need_restore": radio_at_risk,
            "rp2040_may_need_restore": rp_at_risk, "source_rp2040_image": source["rp2040"]["image"] if rp_at_risk else None,
            "source_esp32_segments": source["esp32"]["segments"] if radio_at_risk else [],
            "private_host_record_gate": private_record_gate, "steps": steps,
            "automatic_resume_available": False, "automatic_rollback_available": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--from-pair", required=True)
    parser.add_argument("--to-pair", required=True)
    parser.add_argument("--reinstall", action="store_true",
                        help="Read-only plan to deliberately rewrite both processors with one verified pair")
    parser.add_argument("--stopped-stage", help="Show a read-only rollback plan for an interrupted stage")
    args = parser.parse_args()
    preflight = load_preflight()
    root = args.package_root.resolve()
    preflight.require(root.is_dir() and not args.package_root.is_symlink(),
                      "Package root is missing or is a symlink")
    preflight.require(args.manifest.is_file() and not args.manifest.is_symlink(),
                      "Manifest is missing or is a symlink")
    manifest = json.loads(args.manifest.read_text())
    preflight.verify_manifest(root, manifest)
    if args.stopped_stage:
        plan = interrupted_recovery_plan(manifest, args.from_pair, args.to_pair,
                                         args.stopped_stage, reinstall=args.reinstall)
    else:
        plan = transition_plan(manifest, args.from_pair, args.to_pair,
                               reinstall=args.reinstall)
    print(json.dumps(plan, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"Release plan stopped: {error}")
