#!/usr/bin/env python3
"""Package an offline Leviathan rehearsal without enabling any flash path."""

import argparse
import hashlib
import importlib.util
import json
import plistlib
import re
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WIRELESS_SHA256 = "cc60e2b51cb346a74ec716528953878718b190a28862e9ad157172919550e790"
INTEGRATED_FEATURES = {
    "DISCONNECT_TIMEOUT", "FACE_SEQUENCE", "GRIP_TRACE", "GRIP_VISUAL",
    "HOST_AUTO", "HOST_CAPTURE", "HOST_CONFIG", "HOST_CONTROL",
    "HOST_FORGET_SYNC", "HOST_MANUAL", "HOST_PROFILE", "HOST_SLOT_GUARD",
    "NS2_USB_ENROLL", "OUTPUT_RGB", "POWERON_WAKE", "PROFILE_RESTORE", "PROFILE_SNAPSHOT",
    "PROGRAMMING_MODE", "RECONNECT_GRACE", "RGB_RULES", "RGB_TELEMETRY",
    "SECURE_BLE_CONFIG", "STARTUP_GUARD", "STARTUP_PROFILES", "TURBO",
}
DISABLED_EXPERIMENTS = {"GRIP_SHUTDOWN", "NATIVE_WAKE", "WAKE_EARLY_RGB"}
CANDIDATE_FEATURES = (INTEGRATED_FEATURES - {"GRIP_TRACE", "GRIP_VISUAL"}) | \
    {"GRIP_SHUTDOWN", "WAKE_EARLY_RGB"}
CANDIDATE_DISABLED = {"GRIP_TRACE", "GRIP_VISUAL", "NATIVE_WAKE"}


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def revision(path: Path) -> str:
    if subprocess.run(["git", "-C", str(path), "status", "--porcelain"],
                      check=True, capture_output=True, text=True).stdout.strip():
        raise ValueError(f"Commit intended changes before packaging: {path}")
    return subprocess.run(["git", "-C", str(path), "rev-parse", "HEAD"],
                          check=True, capture_output=True, text=True).stdout.strip()


def packaging_only_changes(changed: list[str]) -> bool:
    return all(name.startswith("docs/") or name.startswith("tests/") or
               name.startswith("apps/HojaConfig/Tests/") or
               name in ("scripts/package-leviathan-candidate.py",
                        "scripts/package-leviathan-unified-rehearsal.py") for name in changed)


def app_only_changes(changed: list[str]) -> bool:
    installer_only = {"scripts/gcu-release-plan.py", "scripts/gcu-update-sequence.py",
                      "scripts/gcu-unified-installer.py",
                      "scripts/gcu-owner-update.py", "scripts/leviathan-app-upgrade.py"}
    return all(
        name.startswith("apps/HojaConfig/") or name in installer_only or
        packaging_only_changes([name])
        for name in changed)


def no_app_source_changes(changed: list[str]) -> bool:
    return all(not name.startswith("apps/HojaConfig/") or
               name.startswith("apps/HojaConfig/Tests/") for name in changed)


def checked_build_revision(build_revision: str, package_revision: str,
                           allowed_changes=packaging_only_changes) -> str:
    resolved = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--verify",
                               f"{build_revision}^{{commit}}"], check=True,
                              capture_output=True, text=True).stdout.strip()
    subprocess.run(["git", "-C", str(ROOT), "merge-base", "--is-ancestor",
                    resolved, package_revision], check=True)
    changed = subprocess.run(["git", "-C", str(ROOT), "diff", "--name-only",
                              resolved, package_revision], check=True,
                             capture_output=True, text=True).stdout.splitlines()
    if not allowed_changes(changed):
        raise ValueError("Production source changed after the recorded build")
    return resolved


def checked_app_revision(app: Path, package_revision: str) -> str:
    receipt = app / "Contents/Resources/Leviathan-Source-Revision.txt"
    if not receipt.is_file():
        raise ValueError("Mac app lacks a clean source revision receipt")
    source_revision = receipt.read_text().strip()
    if not re.fullmatch(r"[0-9a-f]{40}", source_revision):
        raise ValueError("Mac app lacks a clean source revision receipt")
    return checked_build_revision(source_revision, package_revision,
                                  no_app_source_changes)


def feature_flags(cache: Path, core_bin: Path, profile: str) -> dict[str, bool]:
    expected = cache.resolve().parent.parent / "source/builds/gcu_1"
    if core_bin.resolve().parent != expected.resolve() or cache.name != "CMakeCache.txt":
        raise ValueError("CMake cache does not belong to the selected RP2040 build")
    flags = {}
    for line in cache.read_text().splitlines():
        match = re.fullmatch(r"HOJA_GCU_R4K_([A-Z0-9_]+):BOOL=(ON|OFF|0|1)", line)
        if match:
            flags[match[1]] = match[2] in ("ON", "1")
        match = re.fullmatch(r"HOJA_NS2_USB_ENROLL:BOOL=(ON|OFF|0|1)", line)
        if match:
            flags["NS2_USB_ENROLL"] = match[1] in ("ON", "1")
    if not (INTEGRATED_FEATURES | DISABLED_EXPERIMENTS) <= flags.keys():
        raise ValueError("CMake cache lacks expected GCU-R4K feature switches")
    if profile == "integrated-rehearsal":
        if any(not flags[name] for name in INTEGRATED_FEATURES) or \
                any(flags[name] for name in DISABLED_EXPERIMENTS):
            raise ValueError("Build is not the reviewed integrated source feature set")
    elif profile == "integrated-physical-candidate":
        if any(not flags[name] for name in CANDIDATE_FEATURES) or \
                any(flags[name] for name in CANDIDATE_DISABLED):
            raise ValueError("Build is not the reviewed physical-candidate feature set")
    elif any(flags.values()):
        raise ValueError("Baseline profile cannot contain optional GCU features")
    return dict(sorted(flags.items()))


def integration_settings(cache: Path, profile: str) -> tuple[int, bool]:
    cache_text = cache.read_text()
    wake_window = re.search(r"^HOJA_GCU_R4K_WAKE_WINDOW_MS:STRING=(\d+)$",
                            cache_text, re.MULTILINE)
    if not wake_window:
        raise ValueError("CMake cache lacks the wake window used by this image")
    usb_pairing = re.search(r"^HOJA_NS2_USB_PAIRING:STRING=([01])$",
                            cache_text, re.MULTILINE)
    if not usb_pairing:
        raise ValueError("CMake cache lacks the native USB pairing setting")
    window_ms, pairing = int(wake_window[1]), usb_pairing[1] == "1"
    if profile in ("integrated-rehearsal", "integrated-physical-candidate") and \
            (window_ms != 9000 or not pairing):
        raise ValueError("Build has not used the reviewed integrated wake/pairing settings")
    return window_ms, pairing


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--core-bin", type=Path, required=True)
    parser.add_argument("--core-uf2", type=Path, required=True)
    parser.add_argument("--wireless-bin", type=Path, required=True)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--build-cache", type=Path, required=True)
    parser.add_argument("--build-source-revision", required=True,
                        help="Root commit from which the RP2040 binary was built")
    parser.add_argument("--profile", choices=("baseline", "integrated-rehearsal",
                                              "integrated-physical-candidate"),
                        required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    device_revision = revision(ROOT)
    library_revision = revision(ROOT / "library/HOJA-LIB-RP2040")
    build_source_revision = checked_build_revision(
        args.build_source_revision, device_revision, app_only_changes)
    app_source_revision = checked_app_revision(args.app, device_revision)
    build_manifest = json.loads((args.core_bin.parent / "manifest.json").read_text())
    version = build_manifest["fw_version"]
    if build_manifest["checksum"] != digest(args.core_bin):
        raise ValueError("RP2040 build manifest does not match the binary")
    flags = feature_flags(args.build_cache, args.core_bin, args.profile)
    window_ms, pairing = integration_settings(args.build_cache, args.profile)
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
        "build_profile": args.profile,
        "build_options": flags,
        "wake_window_ms": window_ms,
        "native_usb_pairing": pairing,
        "cmake_cache_sha256": digest(args.build_cache),
        "hardware": "HandHeldLegend GC Ultimate V1 (GCU-R4K)",
        "compatibility_usb_name": "GCU 1",
        "deployment_status": "RECOVERY_AND_PHYSICAL_ACCEPTANCE_GATED"
        if args.profile == "integrated-physical-candidate" else
        "OFFLINE_SOURCE_REHEARSAL_NOT_AUTHORIZED_FOR_INSTALLATION",
        "core_version": version,
        "wireless_version": "0xB005",
        "mac_app_version": app_info["CFBundleShortVersionString"],
        "mac_app_source_revision": app_source_revision,
        "build_device_source_revision": build_source_revision,
        "package_source_revision": device_revision,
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
        "LEVIATHAN OFFLINE CANDIDATE — RECOVERY AND CONSOLE ACCEPTANCE GATED\n\n"
        if args.profile == "integrated-physical-candidate" else
        "LEVIATHAN OFFLINE SOURCE REHEARSAL — DO NOT INSTALL\n\n"
    )
    with (output / "README.txt").open("a") as readme:
        readme.write(
        f"Build profile: {args.profile}. Feature switches are in Leviathan-manifest.json.\n"
        "These files carry product names; the controller's compatible USB and "
        "Bluetooth identities are unchanged. Physical qualification is not "
        "implied. The independently usable, "
        "owner-local GCU-R4K-Recovery kit is not replaced or copied here.\n"
        )
    (output / "SHA256SUMS").write_text("".join(
        f"{digest(path)}  {path.name}\n" for path in sorted(output.iterdir())
        if path.is_file() and path.name != "SHA256SUMS"))
    print(f"Packaged offline Leviathan rehearsal at {output}")


if __name__ == "__main__":
    main()
