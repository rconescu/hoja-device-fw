#!/usr/bin/env python3
"""Bind the installed diagnostic and an offline Leviathan image to the guarded installer.

Only an owner-local package is produced. A reviewed RP2040-only transition may
introduce hosts-v1 after a fresh ROM backup proves that no host record exists;
all other host-record transitions remain blocked.
"""

import argparse
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / "GCU-R4K-Local"
REQUIRED_RECORDS = ["hosts-v1", "rgb-v2", "turbo-v1", "sequence-v1"]
REVIEWED_CORE_VERSIONS = {1798534807, 1798534808, 1798534809, 1798534810}


def candidate_profile_allowed(manifest):
    version = manifest.get("core_version")
    status = manifest.get("deployment_status")
    profile = manifest.get("build_profile")
    if version in (1798534807, 1798534808):
        return status == "OFFLINE_SOURCE_REHEARSAL_NOT_AUTHORIZED_FOR_INSTALLATION" and \
            profile == "integrated-rehearsal"
    if version not in (1798534809, 1798534810) or \
            status != "RECOVERY_AND_PHYSICAL_ACCEPTANCE_GATED" or \
            profile != "integrated-physical-candidate":
        return False
    flags = manifest.get("build_options", {})
    return all(flags.get(name) is True for name in
               ("POWERON_WAKE", "GRIP_SHUTDOWN", "WAKE_EARLY_RGB")) and \
        all(flags.get(name) is False for name in
            ("NATIVE_WAKE", "GRIP_TRACE", "GRIP_VISUAL"))


def module(filename, name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / filename)
    loaded = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loaded)
    return loaded


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def require_local(path, *, directory=False):
    path = path.absolute()
    local = LOCAL.absolute()
    if not path.is_relative_to(local) or \
            (not path.is_dir() if directory else not path.is_file()):
        raise ValueError("Select an existing, nonsymlinked owner-local artifact")
    current = local
    for part in path.relative_to(local).parts:
        current = current / part
        if current.is_symlink():
            raise ValueError("Symlink in owner-local artifact path")
    return path


def checked_app_archive(archive, manifest):
    """Verify the distributed app itself before admitting it to a pair package."""
    with zipfile.ZipFile(archive) as bundle:
        names = set()
        extracted_names = set()
        total_size = 0
        for entry in bundle.infolist():
            name = entry.filename
            parts = Path(name).parts
            canonical = "/".join(parts) + ("/" if entry.is_dir() else "")
            extracted = "/".join(parts).casefold()
            if name in names or extracted in extracted_names or name != canonical or \
                    not parts or parts[0] not in ("Leviathan.app", "__MACOSX") or \
                    name.startswith("/") or ".." in parts or "\\" in name:
                raise ValueError("Mac app archive contains an unsafe or duplicate path")
            if parts[0] == "__MACOSX" and len(parts) > 1 and parts[1] != "Leviathan.app":
                raise ValueError("Mac app archive contains an unexpected resource path")
            # An app bundle should contain only files and directories, never links.
            mode = (entry.external_attr >> 16) & 0o170000
            if mode not in (0, 0o100000, 0o040000) or \
                    (mode == 0o040000 and not entry.is_dir()) or \
                    (mode == 0o100000 and entry.is_dir()):
                raise ValueError("Mac app archive contains a special file")
            total_size += entry.file_size
            if total_size > 512 * 1024 * 1024:
                raise ValueError("Mac app archive exceeds the size budget")
            names.add(name)
            extracted_names.add(extracted)
        required = {
            "Leviathan.app/Contents/Info.plist",
            "Leviathan.app/Contents/MacOS/HojaConfigMac",
            "Leviathan.app/Contents/Resources/Leviathan.icns",
            "Leviathan.app/Contents/Resources/Leviathan-Source-Revision.txt",
            "Leviathan.app/Contents/Frameworks/libusb-1.0.0.dylib",
        }
        if not required <= names:
            raise ValueError("Mac app archive lacks required bundle resources")
    with tempfile.TemporaryDirectory(prefix="leviathan-app-check-") as temporary:
        subprocess.run(["ditto", "-x", "-k", str(archive), temporary], check=True,
                       capture_output=True)
        app = Path(temporary) / "Leviathan.app"
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        if info.get("CFBundleIdentifier") != "com.rconescu.gcuconfig.macos" or \
                info.get("CFBundleName") != "Leviathan" or \
                info.get("CFBundleShortVersionString") != manifest["mac_app_version"]:
            raise ValueError("Mac app archive has the wrong upgrade identity or version")
        receipt = (app / "Contents/Resources/Leviathan-Source-Revision.txt").read_text().strip()
        if receipt != manifest["mac_app_source_revision"]:
            raise ValueError("Mac app archive source receipt differs from the manifest")
        executable = app / "Contents/MacOS/HojaConfigMac"
        architectures = subprocess.run(["lipo", "-archs", str(executable)], check=True,
                                       capture_output=True, text=True).stdout.split()
        if "arm64" not in architectures:
            raise ValueError("Mac app archive lacks Apple Silicon executable code")
        dependencies = subprocess.run(["otool", "-L", str(executable)], check=True,
                                      capture_output=True, text=True).stdout
        if "@executable_path/../Frameworks/libusb-1.0.0.dylib" not in dependencies:
            raise ValueError("Mac app archive does not use its bundled libusb")
        subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)],
                       check=True, capture_output=True)


def checked_candidate(path, packager):
    path = require_local(path, directory=True)
    manifest_path = require_local(path / "Leviathan-manifest.json")
    manifest = json.loads(manifest_path.read_text())
    version = manifest.get("core_version")
    if not candidate_profile_allowed(manifest) or \
            version not in REVIEWED_CORE_VERSIONS or \
            manifest.get("wireless_version") != "0xB005" or \
            manifest.get("wake_window_ms") != 9000:
        raise ValueError("Candidate is not a reviewed offline rehearsal")
    features = manifest.get("build_options", {})
    if not all(features.get(name) is True for name in
               ("HOST_CONFIG", "RGB_RULES", "TURBO", "FACE_SEQUENCE")):
        raise ValueError("Candidate lacks a declared private-record feature")
    if manifest.get("library_source_revision") != packager.revision(
            ROOT / "library/HOJA-LIB-RP2040"):
        raise ValueError("Candidate library revision differs from current source")
    package_revision = packager.revision(ROOT)
    packager.checked_build_revision(manifest["build_device_source_revision"],
                                    package_revision, packager.app_only_changes)
    if version >= 1798534808:
        packager.checked_build_revision(manifest["mac_app_source_revision"],
                                        package_revision, packager.no_app_source_changes)
    expected = {f"Leviathan-Core-{version}.bin",
                f"Leviathan-Core-{version}.uf2", "Leviathan-Wireless-0xB005.bin",
                "Leviathan-macOS.app.zip"}
    if set(manifest.get("files", {})) != expected:
        raise ValueError("Candidate does not contain the expected four payloads")
    for name, digest in manifest["files"].items():
        payload = require_local(path / name)
        if sha(payload) != digest:
            raise ValueError(f"Candidate payload changed: {name}")
    if manifest["files"]["Leviathan-Wireless-0xB005.bin"] != packager.WIRELESS_SHA256:
        raise ValueError("Candidate ESP32 bridge differs from the pinned image")
    listed = {}
    for line in require_local(path / "SHA256SUMS").read_text().splitlines():
        digest, name = line.split("  ", 1)
        if name in listed or sha(require_local(path / name)) != digest:
            raise ValueError("Candidate SHA256SUMS is invalid")
        listed[name] = digest
    if set(listed) != {"README.txt", "Leviathan-manifest.json", *expected}:
        raise ValueError("Candidate SHA256SUMS has unexpected entries")
    if version >= 1798534808:
        checked_app_archive(path / "Leviathan-macOS.app.zip", manifest)
    return manifest


def selected_pairs(source):
    installed = [pair for pair in source["pairs"]
                 if pair["rp2040"]["version"] == 1798534805 and
                 pair["esp32"]["version"] == "0xB005"]
    original = [pair for pair in source["pairs"]
                if pair["rp2040"]["version"] == 1752900969 and
                pair["esp32"]["version"] == "0xA02C"]
    if len(installed) != 1 or len(original) != 1 or installed[0].get("optional_records") != []:
        raise ValueError("Installed diagnostic or original recovery pair is ambiguous")
    return copy.deepcopy(original[0]), copy.deepcopy(installed[0])


def copy_pinned(preflight, description, output, relative):
    source = preflight.verified_file(LOCAL, description)
    destination = output / relative
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, destination)
    if sha(destination) != description["sha256"]:
        raise ValueError("Baseline image changed during packaging")
    return {"path": f"{output.name}/{relative}", "sha256": description["sha256"]}


def candidate_pair(output, candidate, candidate_manifest, installed):
    version = candidate_manifest["core_version"]
    original_radio = installed["esp32"]["segments"]
    for segment in original_radio:
        if segment["offset"] == 0x10000 and segment["image"]["sha256"] != \
                candidate_manifest["files"]["Leviathan-Wireless-0xB005.bin"]:
            raise ValueError("Candidate radio differs from installed bridge")
    core = (candidate / f"Leviathan-Core-{version}.bin").read_bytes()
    reviewed_bootloader = sha_bytes(core[:0x8000])
    if reviewed_bootloader != installed["rp2040"]["reviewed_embedded_bootloader_sha256"]:
        raise ValueError("Candidate embeds a different RP2040 bootloader")
    return {
        "name": f"leviathan-rehearsal-{version}-b005",
        "rp2040": {
            "version": version,
            "image": {"path": f"{output.name}/Leviathan-Core-{version}.uf2",
                      "sha256": candidate_manifest["files"][f"Leviathan-Core-{version}.uf2"]},
            "app_binary": {"path": f"{output.name}/Leviathan-Core-{version}.bin",
                           "sha256": candidate_manifest["files"][f"Leviathan-Core-{version}.bin"]},
            "installed_bootloader_sha256": installed["rp2040"]["installed_bootloader_sha256"],
            "reviewed_embedded_bootloader_sha256": reviewed_bootloader,
        },
        "esp32": {"version": "0xB005", "segments": copy.deepcopy(original_radio)},
        "optional_records": REQUIRED_RECORDS,
        "record_id_count": 11,
    }


def sha_bytes(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--installed-manifest", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.parent != LOCAL.resolve() or output.exists() or args.output.is_symlink():
        raise ValueError("Use a new direct child of the owner-local directory")
    installed_manifest = require_local(args.installed_manifest)
    candidate = require_local(args.candidate, directory=True)
    packager = module("package-leviathan-candidate.py", "leviathan_candidate_packager")
    preflight = module("gcu-release-preflight.py", "leviathan_pair_preflight")
    candidate_manifest = checked_candidate(candidate, packager)
    source = json.loads(installed_manifest.read_text())
    preflight.verify_manifest(LOCAL, source)
    original, installed = selected_pairs(source)
    output.mkdir()
    try:
        for name in candidate_manifest["files"]:
            shutil.copy2(candidate / name, output / name)
        for name in ("Leviathan-manifest.json", "README.txt"):
            shutil.copy2(candidate / name, output / name)
        installed["rp2040"]["image"] = copy_pinned(
            preflight, installed["rp2040"]["image"], output, "baseline/core-4805.uf2")
        installed["rp2040"]["app_binary"] = copy_pinned(
            preflight, installed["rp2040"]["app_binary"], output, "baseline/core-4805.bin")
        for segment in installed["esp32"]["segments"]:
            segment["image"] = copy_pinned(preflight, segment["image"], output,
                f"baseline/esp32-{segment['offset']:05x}.bin")
        target = candidate_pair(output, candidate, candidate_manifest, installed)
        compatibility = {key: copy.deepcopy(source[key]) for key in
                         ("schema", "hardware", "recovery", "private_calibration",
                          "private_configuration")}
        compatibility["pairs"] = [original, installed, target]
        (output / "compatibility.json").write_text(
            json.dumps(compatibility, indent=2, sort_keys=True) + "\n")
        preflight.verify_manifest(LOCAL, compatibility)
        subprocess.run(["python3", str(ROOT / "scripts/package-gcu-unified-installer.py"),
                        "--output", str(output)], check=True)
        if candidate_manifest["core_version"] in (1798534809, 1798534810):
            readme = (
                "LEVIATHAN PHYSICAL CANDIDATE — RECOVERY AND CONSOLE ACCEPTANCE GATED\n\n"
                "This package verifies the installed 4805 image, original recovery image, "
                f"and uninstalled {candidate_manifest['core_version']} candidate together. "
                "Only the RP2040 application "
                "changes; ESP32 0xB005 stays installed. Before any write, the guarded "
                "installer must capture a fresh ROM private-area backup and reject any "
                "existing or torn host record. The historical snapshot in compatibility.json "
                "is not that backup. A radio change, reinstall, host-record rollback or "
                "lower-capacity downgrade remains blocked. Physical boot, repeated wake, "
                "reconnection and Change Grip/Order acceptance remain unverified. "
                "Installer.command and GuidedUpdate.command are read-only planners; "
                "unified execution is disabled. Do not use this package to flash.\n")
        else:
            readme = (
                "LEVIATHAN OFFLINE SOURCE REHEARSAL — DO NOT INSTALL\n\n"
                "This package is for offline review only. It does not authorize an "
                "installation or establish hardware recovery qualification.\n")
        (output / "README.txt").write_text(readme)
        lines = []
        for file in sorted(output.rglob("*")):
            if file.is_symlink():
                raise ValueError("Symlink in the unified rehearsal package")
            if file.is_file() and file.name != "SHA256SUMS":
                lines.append(f"{sha(file)}  {file.relative_to(output)}\n")
        (output / "SHA256SUMS").write_text("".join(lines))
        preflight.verify_manifest(LOCAL, compatibility)
        print(f"Verified read-only unified rehearsal at {output}")
    except Exception:
        shutil.rmtree(output)
        raise


if __name__ == "__main__":
    main()
