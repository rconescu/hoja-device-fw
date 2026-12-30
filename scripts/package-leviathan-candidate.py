#!/usr/bin/env python3
"""Package an offline Leviathan rehearsal without enabling any flash path."""

import argparse
import hashlib
import importlib.util
import json
import plistlib
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WIRELESS_SHA256 = "cc60e2b51cb346a74ec716528953878718b190a28862e9ad157172919550e790"


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def revision(path: Path) -> str:
    if subprocess.run(["git", "-C", str(path), "status", "--porcelain"],
                      check=True, capture_output=True, text=True).stdout.strip():
        raise ValueError(f"Commit intended changes before packaging: {path}")
    return subprocess.run(["git", "-C", str(path), "rev-parse", "HEAD"],
                          check=True, capture_output=True, text=True).stdout.strip()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--core-bin", type=Path, required=True)
    parser.add_argument("--core-uf2", type=Path, required=True)
    parser.add_argument("--wireless-bin", type=Path, required=True)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    device_revision = revision(ROOT)
    library_revision = revision(ROOT / "library/HOJA-LIB-RP2040")
    build_manifest = json.loads((args.core_bin.parent / "manifest.json").read_text())
    version = build_manifest["fw_version"]
    if build_manifest["checksum"] != digest(args.core_bin):
        raise ValueError("RP2040 build manifest does not match the binary")
    spec = importlib.util.spec_from_file_location(
        "leviathan_uf2_check", ROOT / "scripts/gcu-uf2-app.py")
    uf2_check = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(uf2_check)
    core = args.core_bin.read_bytes()
    uf2_check.application_from_uf2(
        args.core_uf2.read_bytes(), core[:uf2_check.BOOT_SIZE], exact_binary=core)
    if digest(args.wireless_bin) != WIRELESS_SHA256:
        raise ValueError("ESP32 image is not the pinned 0xB005 bridge")
    app_info = plistlib.loads((args.app / "Contents/Info.plist").read_bytes())
    if app_info.get("CFBundleIdentifier") != "com.rconescu.gcuconfig.macos" or \
            app_info.get("CFBundleName") != "Leviathan":
        raise ValueError("Mac app has the wrong upgrade identity")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", str(args.app)],
                   check=True, capture_output=True)
    output = args.output.resolve()
    if output.exists():
        raise ValueError("Refusing to replace an existing package")
    output.mkdir(parents=True)
    files = {
        f"Leviathan-Core-{version}.bin": args.core_bin,
        f"Leviathan-Core-{version}.uf2": args.core_uf2,
        "Leviathan-Wireless-0xB005.bin": args.wireless_bin,
    }
    for name, source in files.items():
        shutil.copy2(source, output / name)
    app_zip = output / "Leviathan-macOS.app.zip"
    subprocess.run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent",
                    str(args.app), str(app_zip)], check=True)
    manifest = {
        "schema": 1,
        "product": "Leviathan Firmware",
        "hardware": "HandHeldLegend GC Ultimate V1 (GCU-R4K)",
        "compatibility_usb_name": "GCU 1",
        "deployment_status": "OFFLINE_SOURCE_REHEARSAL_NOT_AUTHORIZED_FOR_INSTALLATION",
        "core_version": version,
        "wireless_version": "0xB005",
        "mac_app_version": app_info["CFBundleShortVersionString"],
        "device_source_revision": device_revision,
        "library_source_revision": library_revision,
        "files": {name: digest(output / name) for name in [*files, app_zip.name]},
        "recovery": "Existing owner-local GCU-R4K-Recovery kit remains separate and unchanged",
        "open_gates": ["Switch 2 repeated wake and Change Grip/Order physical diagnosis",
                       "Private top-area ROM restoration and mixed-pair recovery qualification",
                       "Integrated optional-feature physical acceptance"],
    }
    (output / "Leviathan-manifest.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    (output / "README.txt").write_text(
        "LEVIATHAN OFFLINE SOURCE REHEARSAL — DO NOT INSTALL\n\n"
        "These files carry product names; the controller's compatible USB and "
        "Bluetooth identities are unchanged. No install authorization or "
        "physical qualification is implied. The independently usable, "
        "owner-local GCU-R4K-Recovery kit is not replaced or copied here.\n"
    )
    (output / "SHA256SUMS").write_text("".join(
        f"{digest(path)}  {path.name}\n" for path in sorted(output.iterdir())
        if path.is_file() and path.name != "SHA256SUMS"))
    print(f"Packaged offline Leviathan rehearsal at {output}")


if __name__ == "__main__":
    main()
