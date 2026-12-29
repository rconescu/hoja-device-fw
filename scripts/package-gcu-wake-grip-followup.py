#!/usr/bin/env python3
"""Package the source-qualified, unapproved RP2040 wake/Grip follow-up image."""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess


ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / "GCU-R4K-Local"
VERSION = 1798534801
SOURCE = "wake-grip-diagnostic-1798534800-b005"
TARGET = "wake-grip-diagnostic-1798534801-b005"
CANDIDATE = LOCAL / f"GCU-R4K-Wake-Grip-Diagnostic-{VERSION}"
PACKAGE = LOCAL / f"GCU-R4K-Enhancement-Wake-Grip-Diagnostic-{VERSION}"
PREVIOUS = LOCAL / "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534800"
UF2_SHA = "0193b1597d06a5d49452551fe837f63f70da9608ea378d73635b93cd9d6b4abe"
BIN_SHA = "e1d2d4731e1829f898095ff9520bdd82a104233239a39f27def7508bda957241"
EMBEDDED_BOOT_SHA = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
INSTALLED_BOOT_SHA = "ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48"
IMAGE_COMMIT = "c576d5f1fac94ce779ba347bc902a1bf31774a89"
LIBRARY_COMMIT = "4b3a9e09e6ab1b99e030d69d0046c9f1cf5e318f"
TOOLS = ("gcu-closed-shell-install.py", "gcu-release-preflight.py",
         "gcu-config-snapshot.py", "gcu-uf2-app.py")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-dir", type=Path, required=True,
                        help="Directory containing the exact gcu_1.uf2 and gcu_1.bin")
    args = parser.parse_args()
    if CANDIDATE.exists() or PACKAGE.exists():
        raise ValueError("Follow-up package exists; preserve and review it before repackaging")
    uf2 = args.build_dir / "gcu_1.uf2"
    binary = args.build_dir / "gcu_1.bin"
    if digest(uf2) != UF2_SHA or digest(binary) != BIN_SHA or \
            hashlib.sha256(binary.read_bytes()[:0x8000]).hexdigest() != EMBEDDED_BOOT_SHA:
        raise ValueError("Exact reviewed image is missing or changed")

    manifest = json.loads((PREVIOUS / "compatibility.json").read_text())
    source = next((pair for pair in manifest["pairs"] if pair["name"] == SOURCE), None)
    if source is None or source["rp2040"]["version"] != 1798534800 or \
            source["esp32"]["version"] != "0xB005" or \
            any(pair["name"] == TARGET for pair in manifest["pairs"]):
        raise ValueError("Installed diagnostic source pair is absent or target is duplicated")
    target = {
        "name": TARGET,
        "rp2040": {
            "version": VERSION,
            "image": {"path": f"{CANDIDATE.name}/gcu_1-diagnostic.uf2", "sha256": UF2_SHA},
            "app_binary": {"path": f"{CANDIDATE.name}/gcu_1-diagnostic.bin", "sha256": BIN_SHA},
            "installed_bootloader_sha256": INSTALLED_BOOT_SHA,
            "reviewed_embedded_bootloader_sha256": EMBEDDED_BOOT_SHA,
        },
        "esp32": source["esp32"],
        "optional_records": [],
    }
    manifest["pairs"].append(target)
    candidate_meta = {
        "schema": 1, "hardware": "GCU-R4K", "rp2040_version": VERSION,
        "esp32_version": "0xB005", "source_pair": SOURCE,
        "image_device_commit": IMAGE_COMMIT, "image_library_commit": LIBRARY_COMMIT,
        "source_date_epoch": VERSION,
        "rp2040_uf2_sha256": UF2_SHA, "rp2040_bin_sha256": BIN_SHA,
        "physical_wake_fix_verified": False,
    }

    CANDIDATE.mkdir(mode=0o700)
    PACKAGE.mkdir(mode=0o700)
    shutil.copy2(uf2, CANDIDATE / "gcu_1-diagnostic.uf2")
    shutil.copy2(binary, CANDIDATE / "gcu_1-diagnostic.bin")
    (CANDIDATE / "candidate.json").write_text(json.dumps(candidate_meta, indent=2) + "\n")
    (CANDIDATE / "README.md").write_text(
        "# Uninstalled RP2040 wake/Grip follow-up diagnostic\n\n"
        "Source-qualified diagnostic only. The controller still runs 1798534800 / 0xB005. "
        "This image adds a pink skipped-mode cue and a green-cyan matching peer-HID/local-GAP "
        "cue; it does not change wake, reconnect or shutdown policy. Yellow still marks "
        "enabled native advertising; white still marks Classic reconnect. Do not copy the UF2 "
        "to RPI-RP2: its embedded bootloader differs from the installed one. Installation "
        "requires separate owner authorization and the app-only closed-case installer.\n"
    )
    (CANDIDATE / "SHA256SUMS").write_text("".join(
        f"{digest(path)}  {path.name}\n" for path in sorted(CANDIDATE.iterdir()) if path.is_file()))

    tools = PACKAGE / "tools"
    tools.mkdir()
    for name in TOOLS:
        shutil.copy2(ROOT / "scripts" / name, tools / name)
    (PACKAGE / "compatibility.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (PACKAGE / "SOURCE-REVISIONS.json").write_text(json.dumps({
        "schema": 1,
        "installer_source_commit": subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "image_device_commit": IMAGE_COMMIT, "image_library_commit": LIBRARY_COMMIT,
        "rp2040_version": VERSION, "rp2040_uf2_sha256": UF2_SHA,
        "rp2040_bin_sha256": BIN_SHA,
        "recovery_manifest_sha256": manifest["recovery"]["manifest_sha256"],
    }, indent=2) + "\n")
    (PACKAGE / "README.md").write_text(
        "# Optional closed-case diagnostic installer\n\n"
        "Prepared, not authorized for installation. This package targets RP2040 1798534801 "
        "from installed 1798534800 and leaves ESP32 0xB005 unchanged. It writes only RP2040 "
        "application sectors, preserving the installed bootloader and private area. A fresh "
        "owner-only nine-block snapshot in `Private Before 1798534801` is required before "
        "`install`. `probe` is non-writing. An interrupted write can be resumed on the same "
        "Mac USB port using its private receipt. A completed nonbooting application may still "
        "require hardware recovery; keep the shell closed while the controller boots. "
        "No rollback or second flash is automatic. Verify `SHA256SUMS` and the recovery kit "
        "before any separately authorized installation.\n"
    )
    launcher = """#!/bin/zsh
set -euo pipefail
here=${0:A:h}
root=${here:h}
kit="$root/GCU-R4K-Recovery"
python="$kit/runtime/bin/python3.13"
[[ -x "$python" ]] || { print -u2 'Bundled recovery Python is missing.'; exit 1; }
cd "$here"
shasum -a 256 -c SHA256SUMS >/dev/null
(cd "$kit" && shasum -a 256 -c SHA256SUMS >/dev/null)
if (( $# == 0 )); then set -- probe; fi
exec "$python" -E -s -B "$here/tools/gcu-closed-shell-install.py" "$@" \\
  --release wake-grip-diagnostic-1798534801 --root "$root"
"""
    path = PACKAGE / "ClosedCaseRP2040.command"
    path.write_text(launcher)
    path.chmod(0o755)
    (PACKAGE / "SHA256SUMS").write_text("".join(
        f"{digest(path)}  {path.relative_to(PACKAGE)}\n"
        for path in sorted(PACKAGE.rglob("*"))
        if path.is_file() and path.name != "SHA256SUMS"))
    spec = importlib.util.spec_from_file_location("gcu_followup_preflight",
                                               tools / "gcu-release-preflight.py")
    preflight = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(preflight)
    preflight.verify_manifest(LOCAL, manifest)
    print("Prepared unapproved follow-up package; image and recovery references passed.")


if __name__ == "__main__":
    main()
