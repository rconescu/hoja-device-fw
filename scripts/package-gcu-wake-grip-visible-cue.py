#!/usr/bin/env python3
"""Package the source-qualified 1798534805 visible-cue diagnostic; never access USB."""

import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess


ROOT = Path(__file__).resolve().parent.parent
LOCAL = ROOT / "GCU-R4K-Local"
VERSION = 1798534805
PREVIOUS = 1798534803
NAME = f"wake-grip-diagnostic-{VERSION}-b005"
IMAGE = LOCAL / f"GCU-R4K-Wake-Grip-Diagnostic-{VERSION}"
PACKAGE = LOCAL / f"GCU-R4K-Enhancement-Wake-Grip-Diagnostic-{VERSION}"
OLD_PACKAGE = LOCAL / f"GCU-R4K-Enhancement-Wake-Grip-Diagnostic-{PREVIOUS}"
BUILD = Path("/tmp/gcu-wake-grip-1798534805/grip-channel-events/source/builds/gcu_1")
UF2_SHA = "da95f13a75f6adba4b39bc4a8ca8e8d025f4f2023def73ffd461335b6523744f"
BIN_SHA = "05bc299578a281ddb9bce6633e68f1391b6a089ac8de6aa487155690d5df84b6"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_hashes(directory):
    files = sorted(p for p in directory.rglob("*") if p.is_file() and p.name != "SHA256SUMS")
    (directory / "SHA256SUMS").write_text("".join(
        f"{digest(path)}  {path.relative_to(directory)}\n" for path in files))


def main():
    if IMAGE.exists() or PACKAGE.exists():
        raise ValueError("The exact diagnostic package already exists; preserve it")
    old_hashes = OLD_PACKAGE / "SHA256SUMS"
    subprocess.run(["shasum", "-a", "256", "-c", str(old_hashes)], cwd=OLD_PACKAGE,
                   check=True, stdout=subprocess.DEVNULL)
    uf2, binary = BUILD / "gcu_1.uf2", BUILD / "gcu_1.bin"
    if digest(uf2) != UF2_SHA or digest(binary) != BIN_SHA:
        raise ValueError("Target build differs from the independently checked source build")
    previous = json.loads((OLD_PACKAGE / "compatibility.json").read_text())
    source = next((p for p in previous["pairs"] if p["name"] ==
                   f"wake-grip-diagnostic-{PREVIOUS}-b005"), None)
    if source is None or source["rp2040"]["version"] != PREVIOUS or \
            source["esp32"]["version"] != "0xB005":
        raise ValueError("Unexpected installed source pair")
    if any(p["name"] == NAME for p in previous["pairs"]):
        raise ValueError("Duplicate target pair")
    target = json.loads(json.dumps(source))
    target["name"] = NAME
    rp = target["rp2040"]
    rp["version"] = VERSION
    rp["image"] = {"path": f"{IMAGE.name}/gcu_1-diagnostic.uf2", "sha256": UF2_SHA}
    rp["app_binary"] = {"path": f"{IMAGE.name}/gcu_1-diagnostic.bin", "sha256": BIN_SHA}
    previous["pairs"].append(target)

    IMAGE.mkdir(mode=0o700)
    PACKAGE.mkdir(mode=0o700)
    shutil.copy2(uf2, IMAGE / "gcu_1-diagnostic.uf2")
    shutil.copy2(binary, IMAGE / "gcu_1-diagnostic.bin")
    (IMAGE / "candidate.json").write_text(json.dumps({
        "schema": 1, "hardware": "GCU-R4K", "rp2040_version": VERSION,
        "esp32_version": "0xB005", "source_pair": source["name"],
        "image_device_commit": subprocess.check_output(
            ["git", "-C", str(ROOT), "rev-parse", "HEAD"], text=True).strip(),
        "image_library_commit": subprocess.check_output(
            ["git", "-C", str(ROOT / "library/HOJA-LIB-RP2040"), "rev-parse", "HEAD"],
            text=True).strip(),
        "source_date_epoch": VERSION, "rp2040_uf2_sha256": UF2_SHA,
        "rp2040_bin_sha256": BIN_SHA, "physical_wake_fix_verified": False,
    }, indent=2) + "\n")
    (IMAGE / "README.md").write_text(
        "# Source-only wake and Grip visible-cue diagnostic\n\n"
        "This is an uninstalled RP2040 diagnostic, not a wake or Grip fix. "
        "It carries the 4804 channel trace and renders one-shot startup cues "
        "on Auto mode's actual LED frame, including after Classic begins. "
        "Yellow still means native advertising started; white still means "
        "Classic reconnect. No automatic Grip shutdown is enabled. "
        "Installation requires separate explicit authorization.\n")
    write_hashes(IMAGE)

    tools = PACKAGE / "tools"
    tools.mkdir()
    for name in ("gcu-closed-shell-install.py", "gcu-release-preflight.py",
                 "gcu-config-snapshot.py", "gcu-uf2-app.py"):
        shutil.copy2(ROOT / "scripts" / name, tools / name)
    (PACKAGE / "compatibility.json").write_text(json.dumps(previous, indent=2) + "\n")
    (PACKAGE / "SOURCE-REVISIONS.json").write_text(json.dumps({
        "schema": 1, "installer_source_commit": subprocess.check_output(
            ["git", "-C", str(ROOT), "rev-parse", "HEAD"], text=True).strip(),
        "image_device_commit": subprocess.check_output(
            ["git", "-C", str(ROOT), "rev-parse", "HEAD"], text=True).strip(),
        "image_library_commit": subprocess.check_output(
            ["git", "-C", str(ROOT / "library/HOJA-LIB-RP2040"), "rev-parse", "HEAD"],
            text=True).strip(),
        "rp2040_version": VERSION,
        "rp2040_uf2_sha256": UF2_SHA, "rp2040_bin_sha256": BIN_SHA,
        "recovery_manifest_sha256": previous["recovery"]["manifest_sha256"],
    }, indent=2) + "\n")
    (PACKAGE / "README.md").write_text(
        "# Closed-case visible-cue diagnostic\n\n"
        "Prepared for a separately authorized RP2040 app-only installation "
        f"from {PREVIOUS} to {VERSION}. ESP32 0xB005 stays unchanged. "
        "First capture a fresh private settings backup and verify the recovery "
        "kit. `./ClosedCaseRP2040.command probe` performs a non-writing check. "
        "Only `install`, after explicit owner authorization, writes the app. "
        "Do not copy the UF2 to RPI-RP2: its embedded bootloader differs from "
        "the protected installed bootloader. A nonbooting app could require "
        "hardware BOOTSEL access. No rollback or second write is automatic.\n")
    launcher = f'''#!/bin/zsh
set -euo pipefail
here=${{0:A:h}}
root=${{here:h}}
kit="$root/GCU-R4K-Recovery"
python="$kit/runtime/bin/python3.13"
cd "$here"
shasum -a 256 -c SHA256SUMS >/dev/null
(cd "$kit" && shasum -a 256 -c SHA256SUMS >/dev/null)
if (( $# == 0 )); then set -- probe; fi
exec "$python" -E -s -B "$here/tools/gcu-closed-shell-install.py" "$@" \\
  --release wake-grip-diagnostic-{VERSION} --root "$root"
'''
    command = PACKAGE / "ClosedCaseRP2040.command"
    command.write_text(launcher)
    command.chmod(0o755)
    write_hashes(PACKAGE)
    spec = importlib.util.spec_from_file_location("gcu_preflight", tools / "gcu-release-preflight.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.verify_manifest(LOCAL, previous)
    print(f"Prepared uninstalled {VERSION} diagnostic; firmware and recovery references passed")


if __name__ == "__main__":
    main()
