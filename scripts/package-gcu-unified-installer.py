#!/usr/bin/env python3
"""Create the owner-local offline installer alongside the verified recovery kit.

Only public installer source is copied. The private compatibility manifest stays
under GCU-R4K-Local and is never written into a Git-tracked directory.
"""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parent.parent
LOCAL = ROOT / "GCU-R4K-Local"
OUTPUT = LOCAL / "GCU-R4K-Enhancement"
SOURCES = (
    "gcu-release-preflight.py",
    "gcu-uf2-app.py",
    "gcu-closed-shell-install.py",
    "gcu-closed-shell-radio.py",
    "gcu-ns1-rom-fingerprint.py",
    "gcu-ch340-auto.py",
    "gcu-closed-case-rom-top.py",
    "gcu-release-plan.py",
    "gcu-config-snapshot.py",
    "gcu-update-sequence.py",
    "gcu-unified-installer.py",
    "gcu-pair-resume-receipt.py",
    "gcu-owner-update.py",
    "gcu-turbo-settings.py",
    "gcu-rgb-settings.py",
    "gcu-sequence-settings.py",
    "gcu-host-record-inspect.py",
    "gcu-picoboot-read.py",
    "gcu-top-restore-plan.py",
    "gcu-top-restore-experimental.py",
    "gcu-top-backup-identity.py",
    "gcu-picotool-top-backend.py",
    "gcu-top-restore-sequence.py",
    "gcu-private-sector-trial.py",
)
PICOTOOL_SOURCE = LOCAL / "Picotool-Qualification-2.3.1"
PICOTOOL_MANIFEST_SHA256 = "46fa937622e97e26b6b817ca612d5a3b00ff436f72372bf0d653a5b1106c9487"
PICOTOOL_FILES = ("bin/picotool", "lib/libusb-1.0.0.dylib", "LICENSE.TXT",
                  "lib/LICENSE.txt", "README.txt")
LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
python="$root/GCU-R4K-Recovery/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS
exec "$python" -E -s -B "$here/tools/gcu-unified-installer.py" \\
  --package-root "$root" --manifest "$here/compatibility.json" "$@"
"""
GUIDED_UPDATE_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
python="$root/GCU-R4K-Recovery/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS
(cd "$root/GCU-R4K-Recovery" && shasum -a 256 -c SHA256SUMS >/dev/null)
exec "$python" -E -s -B "$here/tools/gcu-owner-update.py" --package "$here"
"""
CLOSED_CASE_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
kit="$root/GCU-R4K-Recovery"
python="$kit/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS >/dev/null
(cd "$kit" && shasum -a 256 -c SHA256SUMS >/dev/null)
if (( $# == 0 )); then
  set -- probe
fi
exec "$python" -E -s -B "$here/tools/gcu-closed-shell-install.py" "$@" --root "$root"
"""
CLOSED_CASE_RADIO_LAUNCHER = CLOSED_CASE_LAUNCHER.replace(
    'set -- probe', 'set -- plan').replace(
    'gcu-closed-shell-install.py', 'gcu-closed-shell-radio.py')
PRIVATE_CAPTURE_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
kit="$root/GCU-R4K-Recovery"
python="$kit/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS >/dev/null
(cd "$kit" && shasum -a 256 -c SHA256SUMS >/dev/null)
exec "$python" -E -s -B "$here/tools/gcu-closed-case-snapshot.py" --root "$root" "$@"
"""
ROM_TOP_LAUNCHER = PRIVATE_CAPTURE_LAUNCHER.replace(
    "gcu-closed-case-snapshot.py", "gcu-closed-case-rom-top.py")
PRIVATE_CLOSED_RESTORE_LAUNCHER = PRIVATE_CAPTURE_LAUNCHER.replace(
    "gcu-closed-case-snapshot.py", "gcu-closed-case-top-restore.py")
TURBO_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
python="$root/GCU-R4K-Recovery/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS
exec "$python" -E -s -B "$here/tools/gcu-turbo-settings.py" \\
  "$@" --kit "$root/GCU-R4K-Recovery"
"""
RGB_LAUNCHER = TURBO_LAUNCHER.replace("gcu-turbo-settings.py", "gcu-rgb-settings.py")
SEQUENCE_LAUNCHER = TURBO_LAUNCHER.replace("gcu-turbo-settings.py", "gcu-sequence-settings.py")
HOST_POOL_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
python="$root/GCU-R4K-Recovery/runtime/bin/python3.13"
kit="$root/GCU-R4K-Recovery"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS
(cd "$kit" && shasum -a 256 -c SHA256SUMS >/dev/null)
libhash=$(awk '$2 == "tools/libusb-1.0.0.dylib" {print $1}' "$kit/SHA256SUMS")
if [[ ${#libhash} -ne 64 ]]; then
  print -u2 'Verified libusb hash is missing from the recovery kit.'
  exit 1
fi
exec "$python" -E -s -B "$here/tools/gcu-picoboot-read.py" \\
  --libusb "$kit/tools/libusb-1.0.0.dylib" --libusb-sha256 "$libhash" "$@"
"""
PRIVATE_COMPARE_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
python="$root/GCU-R4K-Recovery/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
if (( $# != 2 )); then
  print -u2 'Usage: PrivateTopCompare.command BEFORE-PRIVATE-DUMP AFTER-PRIVATE-DUMP'
  exit 2
fi
cd "$here"
shasum -a 256 -c SHA256SUMS >/dev/null
exec "$python" -E -s -B "$here/tools/gcu-host-record-inspect.py" "$1" "$2"
"""
TOP_RESTORE_PLAN_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
python="$root/GCU-R4K-Recovery/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS
exec "$python" -E -s -B "$here/tools/gcu-top-restore-plan.py" "$@"
"""
RECOVERY_PLAN_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
python="$root/GCU-R4K-Recovery/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS
exec "$python" -E -s -B "$here/tools/gcu-release-plan.py" \\
  --package-root "$root" --manifest "$here/compatibility.json" "$@"
"""
TOP_RESTORE_LAUNCHER = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
kit="$root/GCU-R4K-Recovery"
python="$kit/runtime/bin/python3.13"
if [[ ! -x "$python" ]]; then
  print -u2 'Bundled recovery Python is missing.'
  exit 1
fi
cd "$here"
shasum -a 256 -c SHA256SUMS
kitsha=$(shasum -a 256 "$kit/SHA256SUMS" | awk '{print $1}')
if [[ "$kitsha" != "29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377" ]]; then
  print -u2 'Pinned recovery-kit manifest differs.'
  exit 1
fi
(cd "$kit" && shasum -a 256 -c SHA256SUMS >/dev/null)
picohash=$(awk '$2 == "rom/bin/picotool" {print $1}' SHA256SUMS)
libhash=$(awk '$2 == "rom/lib/libusb-1.0.0.dylib" {print $1}' SHA256SUMS)
if [[ ${#picohash} -ne 64 || ${#libhash} -ne 64 ]]; then
  print -u2 'Verified ROM utility hashes are missing.'
  exit 1
fi
exec "$python" -E -s -B "$here/tools/gcu-top-restore-experimental.py" \\
  --picotool "$here/rom/bin/picotool" --picotool-sha256 "$picohash" \\
  --libusb "$here/rom/lib/libusb-1.0.0.dylib" --libusb-sha256 "$libhash" "$@"
"""
TOP_BIND_LAUNCHER = TOP_RESTORE_LAUNCHER.replace(
    "gcu-top-restore-experimental.py", "gcu-top-backup-identity.py")


def copy_verified_picotool(output):
    manifest = PICOTOOL_SOURCE / "SHA256SUMS"
    if (output / "rom").is_symlink() or (output / "rom/bin").is_symlink() or \
            (output / "rom/lib").is_symlink():
        raise ValueError("Packaged ROM utility directory must not be a symlink")
    if PICOTOOL_SOURCE.is_symlink() or manifest.is_symlink() or not manifest.is_file() or \
            hashlib.sha256(manifest.read_bytes()).hexdigest() != PICOTOOL_MANIFEST_SHA256:
        raise ValueError("Pinned owner-local picotool manifest changed")
    entries = [line.split("  ", 1) for line in manifest.read_text().splitlines()]
    if len(entries) != len(PICOTOOL_FILES) or {name for _, name in entries} != set(PICOTOOL_FILES):
        raise ValueError("Pinned picotool file list changed")
    for digest, relative in entries:
        source = PICOTOOL_SOURCE / relative
        destination = output / "rom" / relative
        if source.is_symlink() or not source.is_file() or destination.is_symlink() or \
                hashlib.sha256(source.read_bytes()).hexdigest() != digest:
            raise ValueError("Pinned picotool file failed integrity verification")
        destination.parent.mkdir(parents=True, exist_ok=True)
        if destination.is_file() and hashlib.sha256(destination.read_bytes()).hexdigest() == digest:
            continue
        descriptor, temporary = tempfile.mkstemp(prefix=".gcu-rom-", dir=destination.parent)
        os.close(descriptor)
        try:
            shutil.copy2(source, temporary)
            if hashlib.sha256(Path(temporary).read_bytes()).hexdigest() != digest:
                raise ValueError("Staged picotool file failed disk readback")
            os.replace(temporary, destination)
        finally:
            Path(temporary).unlink(missing_ok=True)
        if hashlib.sha256(destination.read_bytes()).hexdigest() != digest:
            raise ValueError("Packaged picotool file failed disk readback")


def load_preflight():
    path = ROOT / "scripts/gcu-release-preflight.py"
    spec = importlib.util.spec_from_file_location("gcu_preflight", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=OUTPUT,
                        help="Existing owner-local package directory to update")
    args = parser.parse_args()
    output = args.output.resolve()
    is_hotfix = output.name == "GCU-R4K-Enhancement-Installed-Hotfix-1798360005"
    source_names = SOURCES + (("gcu-closed-case-snapshot.py", "gcu-closed-case-top-restore.py")
                              if is_hotfix else ())
    if output.parent != LOCAL.resolve() or not output.is_dir() or output.is_symlink():
        raise ValueError("Output must be an existing direct child of GCU-R4K-Local")
    source_paths = ["scripts/" + name for name in source_names]
    source_paths.append("scripts/package-gcu-unified-installer.py")
    source_paths.append("docs/enhancement/private-top-restoration.md")
    source_paths.append("docs/enhancement/recovery-plan.md")
    if is_hotfix:
        source_paths.append("docs/qualification/closed-case-owner.md")
        source_paths.append("docs/qualification/private-closed-case-capture.md")
        source_paths.append("docs/qualification/private-closed-case-rom-top.md")
        source_paths.append("docs/qualification/closed-case-private-restore.md")
    dirty = subprocess.check_output(["git", "status", "--porcelain", "--", *source_paths],
                                    cwd=ROOT, text=True)
    if dirty:
        raise ValueError("Commit installer source before creating a reproducible owner package")
    source_revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT,
                                              text=True).strip()
    library_revision = subprocess.check_output(["git", "-C", "library/HOJA-LIB-RP2040",
                                                "rev-parse", "HEAD"], cwd=ROOT,
                                               text=True).strip()
    preflight = load_preflight()
    manifest_path = output / "compatibility.json"
    manifest = json.loads(manifest_path.read_text())
    preflight.verify_manifest(LOCAL, manifest)
    tools = output / "tools"
    tools.mkdir(exist_ok=True)
    for name in source_names:
        shutil.copyfile(ROOT / "scripts" / name, tools / name)
    launcher = output / "Installer.command"
    launcher.write_text(LAUNCHER)
    launcher.chmod(0o755)
    guided_launcher = output / "GuidedUpdate.command"
    guided_launcher.write_text(GUIDED_UPDATE_LAUNCHER)
    guided_launcher.chmod(0o755)
    if is_hotfix:
        closed_launcher = output / "ClosedCaseRP2040.command"
        closed_launcher.write_text(CLOSED_CASE_LAUNCHER)
        closed_launcher.chmod(0o755)
        radio_launcher = output / "ClosedCaseESP32.command"
        radio_launcher.write_text(CLOSED_CASE_RADIO_LAUNCHER)
        radio_launcher.chmod(0o755)
        capture_launcher = output / "PrivateClosedCaseCapture.command"
        capture_launcher.write_text(PRIVATE_CAPTURE_LAUNCHER)
        capture_launcher.chmod(0o755)
        rom_top_launcher = output / "PrivateClosedCaseROMTop.command"
        rom_top_launcher.write_text(ROM_TOP_LAUNCHER)
        rom_top_launcher.chmod(0o755)
        restore_launcher = output / "PrivateClosedCaseRestore.command"
        restore_launcher.write_text(PRIVATE_CLOSED_RESTORE_LAUNCHER)
        restore_launcher.chmod(0o755)
        shutil.copyfile(ROOT / "docs/qualification/closed-case-owner.md",
                        output / "READ-ME-FIRST-CLOSED-CASE.md")
        shutil.copyfile(ROOT / "docs/qualification/private-closed-case-capture.md",
                        output / "PRIVATE-CLOSED-CASE-CAPTURE.md")
        shutil.copyfile(ROOT / "docs/qualification/private-closed-case-rom-top.md",
                        output / "PRIVATE-CLOSED-CASE-ROM-TOP.md")
        shutil.copyfile(ROOT / "docs/qualification/closed-case-private-restore.md",
                        output / "PRIVATE-CLOSED-CASE-RESTORE.md")
    turbo_launcher = output / "TurboSettings.command"
    turbo_launcher.write_text(TURBO_LAUNCHER)
    turbo_launcher.chmod(0o755)
    rgb_launcher = output / "RGBSettings.command"
    rgb_launcher.write_text(RGB_LAUNCHER)
    rgb_launcher.chmod(0o755)
    sequence_launcher = output / "SequenceSettings.command"
    sequence_launcher.write_text(SEQUENCE_LAUNCHER)
    sequence_launcher.chmod(0o755)
    pool_launcher = output / "PrivateTopBackup.command"
    pool_launcher.write_text(HOST_POOL_LAUNCHER)
    pool_launcher.chmod(0o755)
    compare_launcher = output / "PrivateTopCompare.command"
    compare_launcher.write_text(PRIVATE_COMPARE_LAUNCHER)
    compare_launcher.chmod(0o755)
    restore_plan_launcher = output / "PrivateTopRestorePlan.command"
    restore_plan_launcher.write_text(TOP_RESTORE_PLAN_LAUNCHER)
    restore_plan_launcher.chmod(0o755)
    recovery_plan_launcher = output / "RecoveryPlan.command"
    recovery_plan_launcher.write_text(RECOVERY_PLAN_LAUNCHER)
    recovery_plan_launcher.chmod(0o755)
    restore_launcher = output / "PrivateTopRestoreExperimental.command"
    restore_launcher.write_text(TOP_RESTORE_LAUNCHER)
    restore_launcher.chmod(0o755)
    bind_launcher = output / "PrivateTopBindIdentity.command"
    bind_launcher.write_text(TOP_BIND_LAUNCHER)
    bind_launcher.chmod(0o755)
    copy_verified_picotool(output)
    shutil.copyfile(ROOT / "docs/enhancement/private-top-restoration.md",
                    output / "PRIVATE-TOP-RESTORE.md")
    shutil.copyfile(ROOT / "docs/enhancement/recovery-plan.md",
                    output / "RECOVERY-PLAN.md")
    source_record = {"schema": 1, "device_commit": source_revision,
                     "library_commit": library_revision,
                     "recovery_manifest_sha256": manifest["recovery"]["manifest_sha256"]}
    if is_hotfix:
        candidate = LOCAL / "GCU-R4K-Installed-Hotfix-1798360005" / "candidate.json"
        meta = json.loads(candidate.read_text())
        patch = ROOT / meta["patch_file"]
        if meta["rp2040_version"] != 1798360005 or \
                hashlib.sha256(patch.read_bytes()).hexdigest() != meta["patch_sha256"]:
            raise ValueError("Installed-source candidate provenance changed")
        source_record = {"schema": 1,
                         "candidate_device_base": meta["installed_device_base"],
                         "candidate_library_base": meta["installed_library_base"],
                         "candidate_patch": meta["patch_file"],
                         "candidate_patch_sha256": meta["patch_sha256"],
                         "installer_tool_commit": source_revision,
                         "recovery_manifest_sha256": manifest["recovery"]["manifest_sha256"]}
    (output / "SOURCE-REVISIONS.json").write_text(json.dumps(source_record, indent=2) + "\n")
    paths = ["compatibility.json", "Installer.command", "GuidedUpdate.command",
             "TurboSettings.command", "RGBSettings.command",
             "SequenceSettings.command", "PrivateTopBackup.command", "PrivateTopCompare.command",
             "PrivateTopRestorePlan.command",
             "RecoveryPlan.command",
             "PrivateTopRestoreExperimental.command", "PrivateTopBindIdentity.command",
             "PRIVATE-TOP-RESTORE.md",
             "RECOVERY-PLAN.md",
             "SOURCE-REVISIONS.json"] + \
            ["tools/" + name for name in source_names] + ["rom/" + name for name in PICOTOOL_FILES]
    if is_hotfix:
        paths.extend(("ClosedCaseRP2040.command", "ClosedCaseESP32.command",
                      "PrivateClosedCaseCapture.command", "PRIVATE-CLOSED-CASE-CAPTURE.md",
                      "PrivateClosedCaseROMTop.command", "PRIVATE-CLOSED-CASE-ROM-TOP.md",
                      "PrivateClosedCaseRestore.command", "PRIVATE-CLOSED-CASE-RESTORE.md",
                      "READ-ME-FIRST-CLOSED-CASE.md"))
    checksums = []
    for relative in paths:
        path = output / relative
        if path.is_symlink():
            raise ValueError("Installer file unexpectedly became a symlink")
        checksums.append(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {relative}\n")
    (output / "SHA256SUMS").write_text("".join(checksums))
    print(f"Packaged {len(paths)} installer files under {output}; exact firmware and recovery references verified.")


if __name__ == "__main__":
    main()
