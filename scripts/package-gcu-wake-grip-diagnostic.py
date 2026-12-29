#!/usr/bin/env python3
"""Prepare the owner-local, hash-pinned closed-case wake/Grip diagnostic installer.

This only writes files under the ignored GCU-R4K-Local directory. It never
communicates with the controller. Installation remains a separate owner action.
"""

import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess


ROOT = Path(__file__).resolve().parent.parent
LOCAL = ROOT / "GCU-R4K-Local"
CANDIDATE = LOCAL / "GCU-R4K-Wake-Grip-Diagnostic-1798534800"
PACKAGE = LOCAL / "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534800"
PREVIOUS = LOCAL / "GCU-R4K-Enhancement-Wake-Repair-1798360006"
SOURCE_PAIR = "wake-repair-1798360006-b005"
TARGET_PAIR = "wake-grip-diagnostic-1798534800-b005"
UF2_SHA = "de64396309d7128d81a064587e28f68a280cbc7d62d79d7ddfd1a0cf5feeacfb"
BIN_SHA = "0cab7283f76a956814d770b595e28108c7faffe7e76fd5b2e4f379ef9a2ff65f"
EMBEDDED_BOOT_SHA = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
INSTALLED_BOOT_SHA = "ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48"
IMAGE_DEVICE_COMMIT = "ccd6e496fb06a22dc425d5bdb0c49636059c9edb"
IMAGE_LIBRARY_COMMIT = "4b3a9e09e6ab1b99e030d69d0046c9f1cf5e318f"
SOURCES = ("gcu-closed-shell-install.py", "gcu-release-preflight.py",
           "gcu-config-snapshot.py", "gcu-uf2-app.py")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    if PACKAGE.exists():
        raise ValueError("Diagnostic installer already exists; preserve its reviewed copy")
    uf2 = CANDIDATE / "gcu_1-diagnostic.uf2"
    binary = CANDIDATE / "gcu_1-diagnostic.bin"
    if digest(uf2) != UF2_SHA or digest(binary) != BIN_SHA or \
            hashlib.sha256(binary.read_bytes()[:0x8000]).hexdigest() != EMBEDDED_BOOT_SHA:
        raise ValueError("Diagnostic target image changed")
    manifest = json.loads((PREVIOUS / "compatibility.json").read_text())
    source = next((pair for pair in manifest["pairs"] if pair["name"] == SOURCE_PAIR), None)
    if source is None or source["rp2040"]["version"] != 1798360006 or \
            source["esp32"]["version"] != "0xB005" or \
            [pair for pair in manifest["pairs"] if pair["name"] == TARGET_PAIR]:
        raise ValueError("Installed source pair is absent or target is duplicated")
    target = {
        "name": TARGET_PAIR,
        "rp2040": {
            "version": 1798534800,
            "image": {"path": f"{CANDIDATE.name}/{uf2.name}", "sha256": UF2_SHA},
            "app_binary": {"path": f"{CANDIDATE.name}/{binary.name}", "sha256": BIN_SHA},
            "installed_bootloader_sha256": INSTALLED_BOOT_SHA,
            "reviewed_embedded_bootloader_sha256": EMBEDDED_BOOT_SHA,
        },
        "esp32": source["esp32"],
        "optional_records": [],
    }
    manifest["pairs"].append(target)
    candidate_meta = {
        "schema": 1, "hardware": "GCU-R4K", "rp2040_version": 1798534800,
        "esp32_version": "0xB005", "source_pair": SOURCE_PAIR,
        "image_device_commit": IMAGE_DEVICE_COMMIT,
        "image_library_commit": IMAGE_LIBRARY_COMMIT,
        "source_date_epoch": 1798534800,
        "rp2040_uf2_sha256": UF2_SHA, "rp2040_bin_sha256": BIN_SHA,
        "physical_wake_fix_verified": False,
    }
    if (CANDIDATE / "candidate.json").exists():
        raise ValueError("Diagnostic candidate metadata already exists")
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT,
                                       text=True).strip()
    PACKAGE.mkdir(mode=0o700)
    tools = PACKAGE / "tools"
    tools.mkdir()
    for name in SOURCES:
        shutil.copy2(ROOT / "scripts" / name, tools / name)
    (CANDIDATE / "candidate.json").write_text(json.dumps(candidate_meta, indent=2) + "\n")
    (PACKAGE / "compatibility.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (PACKAGE / "SOURCE-REVISIONS.json").write_text(json.dumps({
        "schema": 1, "installer_source_commit": revision,
        "image_device_commit": IMAGE_DEVICE_COMMIT,
        "image_library_commit": IMAGE_LIBRARY_COMMIT,
        "rp2040_version": 1798534800,
        "rp2040_uf2_sha256": UF2_SHA, "rp2040_bin_sha256": BIN_SHA,
        "recovery_manifest_sha256": manifest["recovery"]["manifest_sha256"],
    }, indent=2) + "\n")
    (PACKAGE / "README.md").write_text(
        "# Optional GCU-R4K wake and Change Grip diagnostic installer\n\n"
        "This package is prepared but **not authorized for installation**. It "
        "targets only RP2040 1798534800 from installed 1798360006, with ESP32 "
        "0xB005 unchanged. It preserves the installed HOJA bootloader and private "
        "flash area, including configuration, calibration and pairing. The target "
        "UF2 embeds a different bootloader, so do not copy it to RPI-RP2.\n\n"
        "Before any separately authorized installation, capture a fresh private "
        "nine-block snapshot in `Private Before 1798534800` with the bundled "
        "`tools/gcu-config-snapshot.py` and verify recovery kit checksums. "
        "`./ClosedCaseRP2040.command probe` is a non-writing updater check. "
        "Only `install` can write the RP2040 application; it requires the "
        "owner's separate authorization and typed INSTALL. ESP32 is not written. "
        "An interrupted write may be resumed with the same package, Mac port "
        "and private receipt while GCU 1 Update remains present. A completed "
        "nonbooting application could still require hardware BOOTSEL access. "
        "No rollback or second flash is automatic.\n\n"
        "Yellow and white retain their existing wake and reconnect meanings. "
        "See the candidate README for the optional failed-stage blink and "
        "read-only RAM trace. Sleep/wake and Change Grip behavior still need "
        "physical comparison; this is a diagnostic, not a release.\n"
    )
    launcher = """#!/bin/zsh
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
exec "$python" -E -s -B "$here/tools/gcu-closed-shell-install.py" "$@" \\
  --release wake-grip-diagnostic-1798534800 --root "$root"
"""
    path = PACKAGE / "ClosedCaseRP2040.command"
    path.write_text(launcher)
    path.chmod(0o755)
    files = sorted(p for p in PACKAGE.rglob("*") if p.is_file() and
                   p.name != "SHA256SUMS")
    (PACKAGE / "SHA256SUMS").write_text("".join(
        f"{digest(file)}  {file.relative_to(PACKAGE)}\n" for file in files))
    spec = importlib.util.spec_from_file_location("gcu_diagnostic_preflight",
                                                tools / "gcu-release-preflight.py")
    preflight = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(preflight)
    preflight.verify_manifest(LOCAL, manifest)
    print("Prepared optional diagnostic installer; all firmware and recovery references passed.")


if __name__ == "__main__":
    main()
