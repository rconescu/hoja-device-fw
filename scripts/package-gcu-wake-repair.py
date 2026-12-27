#!/usr/bin/env python3
"""Package the reviewed RP2040 wake repair beside the owner-local recovery kit."""

import hashlib
import json
from pathlib import Path
import shutil
import subprocess


ROOT = Path(__file__).resolve().parent.parent
LOCAL = ROOT / "GCU-R4K-Local"
OLD_PACKAGE = LOCAL / "GCU-R4K-Enhancement-Installed-Hotfix-1798360005"
NEW_PACKAGE = LOCAL / "GCU-R4K-Enhancement-Wake-Repair-1798360006"
CANDIDATE = LOCAL / "GCU-R4K-Wake-Repair-1798360006"
PATCH = ROOT / "patches/installed/55d43ba-wake-repair-cumulative.patch"
EXPECTED_PATCH = "1682b5b66975ab975b1567d48dbff18d801b0a7a872a469a0e560023dd2530ab"
EXPECTED_UF2 = "7a74f7167fe5a240d31a40ed71ff6248326d05764e0149f683b098dd4b7d9c5a"
EXPECTED_BIN = "efa91b414f38462d0e13ed3359a640847830919ac91a84c0953a99b6956cdbb8"
SOURCES = ("gcu-closed-shell-install.py", "gcu-release-preflight.py",
           "gcu-config-snapshot.py")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    if NEW_PACKAGE.exists():
        raise ValueError("Wake repair package already exists; preserve the reviewed copy")
    if digest(PATCH) != EXPECTED_PATCH:
        raise ValueError("Reviewed source patch changed")
    meta = json.loads((CANDIDATE / "candidate.json").read_text())
    if (meta.get("hardware"), meta.get("rp2040_version"), meta.get("esp32_version"),
        meta.get("patch_sha256"), meta.get("rp2040_uf2_sha256"),
        meta.get("rp2040_bin_sha256")) != (
            "GCU-R4K", 1798360006, "0xB005", EXPECTED_PATCH, EXPECTED_UF2, EXPECTED_BIN):
        raise ValueError("Candidate metadata differs from the reviewed build")
    if digest(CANDIDATE / "gcu_r4k.uf2") != EXPECTED_UF2 or \
            digest(CANDIDATE / "gcu_r4k.bin") != EXPECTED_BIN:
        raise ValueError("Candidate image integrity failed")
    if digest(LOCAL / "GCU-R4K-Recovery/SHA256SUMS") != \
            "29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377":
        raise ValueError("Pinned recovery kit manifest changed")

    manifest = json.loads((OLD_PACKAGE / "compatibility.json").read_text())
    old_pair = next((pair for pair in manifest["pairs"] if
                     pair["name"] == "experimental-installed-hotfix-1798360005-b005"), None)
    if old_pair is None:
        raise ValueError("Installed source pair is absent")
    repair_pair = {
        "name": "wake-repair-1798360006-b005",
        "rp2040": {"version": 1798360006,
                   "image": {"path": "GCU-R4K-Wake-Repair-1798360006/gcu_r4k.uf2",
                             "sha256": EXPECTED_UF2}},
        "esp32": old_pair["esp32"],
        "optional_records": [],
    }
    manifest["pairs"].append(repair_pair)
    if len({pair["name"] for pair in manifest["pairs"]}) != len(manifest["pairs"]):
        raise ValueError("Duplicate firmware pair")

    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT,
                                       text=True).strip()
    NEW_PACKAGE.mkdir(mode=0o700)
    tools = NEW_PACKAGE / "tools"
    tools.mkdir()
    for name in SOURCES:
        shutil.copy2(ROOT / "scripts" / name, tools / name)
    (NEW_PACKAGE / "compatibility.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (NEW_PACKAGE / "SOURCE-REVISIONS.json").write_text(json.dumps({
        "schema": 1, "installer_source_commit": revision,
        "candidate_device_base": meta["installed_device_base"],
        "candidate_library_base": meta["installed_library_base"],
        "candidate_patch": meta["patch_file"],
        "candidate_patch_sha256": EXPECTED_PATCH,
        "rp2040_version": 1798360006,
        "rp2040_uf2_sha256": EXPECTED_UF2,
        "rp2040_bin_sha256": EXPECTED_BIN,
        "recovery_manifest_sha256": manifest["recovery"]["manifest_sha256"],
    }, indent=2) + "\n")
    (NEW_PACKAGE / "README.md").write_text(
        "# GCU-R4K closed-case wake repair\n\n"
        "This package installs only RP2040 1798360006. ESP32 0xB005, the HOJA "
        "bootloader, calibration and pairing area are preserved. It requires "
        "the sibling GCU-R4K-Recovery kit and GCU-R4K-Wake-Repair-1798360006 "
        "candidate directory. No internet access is needed.\n\n"
        "With the GCU connected as GCU 1, run `./ClosedCaseRP2040.command probe` "
        "for a non-writing check. `install` writes the application only after "
        "the owner types INSTALL. If an update is interrupted and GCU 1 Update "
        "still enumerates, `resume` checks the private receipt and resends the "
        "same image. Do not begin another flash while a transfer is active. "
        "A nonbooting application may still require the board recovery buttons. "
        "No automatic rollback is performed.\n\n"
        "After installation, verify `1798360006 / 0xB005` and all nine settings "
        "blocks. Battery-start RF and Switch 2 wake require physical tests; "
        "they are not established by installation. Yellow during startup means "
        "HCI wake advertising was enabled; white denotes the Classic gameplay "
        "reconnection phase.\n"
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
  --release wake-repair-1798360006 --root "$root"
"""
    path = NEW_PACKAGE / "ClosedCaseRP2040.command"
    path.write_text(launcher)
    path.chmod(0o755)
    files = [path for path in NEW_PACKAGE.rglob("*") if path.is_file() and
             path.name != "SHA256SUMS"]
    (NEW_PACKAGE / "SHA256SUMS").write_text("".join(
        f"{digest(path)}  {path.relative_to(NEW_PACKAGE)}\n" for path in sorted(files)))
    # The exact manifest and all firmware/recovery references must resolve now.
    import importlib.util
    spec = importlib.util.spec_from_file_location("gcu_repair_preflight",
                                                tools / "gcu-release-preflight.py")
    preflight = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(preflight)
    preflight.verify_manifest(LOCAL, manifest)
    print("Packaged reviewed RP2040 wake repair and verified all recovery references.")


if __name__ == "__main__":
    main()
