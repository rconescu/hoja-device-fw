#!/usr/bin/env python3
"""Create the owner-local offline installer alongside the verified recovery kit.

Only public installer source is copied. The private compatibility manifest stays
under GCU-R4K-Local and is never written into a Git-tracked directory.
"""

import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess


ROOT = Path(__file__).resolve().parent.parent
LOCAL = ROOT / "GCU-R4K-Local"
OUTPUT = LOCAL / "GCU-R4K-Enhancement"
SOURCES = (
    "gcu-release-preflight.py",
    "gcu-release-plan.py",
    "gcu-config-snapshot.py",
    "gcu-update-sequence.py",
    "gcu-unified-installer.py",
    "gcu-turbo-settings.py",
)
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


def load_preflight():
    path = ROOT / "scripts/gcu-release-preflight.py"
    spec = importlib.util.spec_from_file_location("gcu_preflight", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    source_paths = ["scripts/" + name for name in SOURCES]
    source_paths.append("scripts/package-gcu-unified-installer.py")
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
    manifest_path = OUTPUT / "compatibility.json"
    manifest = json.loads(manifest_path.read_text())
    preflight.verify_manifest(LOCAL, manifest)
    tools = OUTPUT / "tools"
    tools.mkdir(exist_ok=True)
    for name in SOURCES:
        shutil.copyfile(ROOT / "scripts" / name, tools / name)
    launcher = OUTPUT / "Installer.command"
    launcher.write_text(LAUNCHER)
    launcher.chmod(0o755)
    turbo_launcher = OUTPUT / "TurboSettings.command"
    turbo_launcher.write_text(TURBO_LAUNCHER)
    turbo_launcher.chmod(0o755)
    (OUTPUT / "SOURCE-REVISIONS.json").write_text(json.dumps({
        "schema": 1, "device_commit": source_revision, "library_commit": library_revision,
        "recovery_manifest_sha256": manifest["recovery"]["manifest_sha256"],
    }, indent=2) + "\n")
    paths = ["compatibility.json", "Installer.command", "TurboSettings.command",
             "SOURCE-REVISIONS.json"] + \
            ["tools/" + name for name in SOURCES]
    checksums = []
    for relative in paths:
        path = OUTPUT / relative
        if path.is_symlink():
            raise ValueError("Installer file unexpectedly became a symlink")
        checksums.append(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {relative}\n")
    (OUTPUT / "SHA256SUMS").write_text("".join(checksums))
    print(f"Packaged {len(paths)} installer files under {OUTPUT}; exact firmware and recovery references verified.")


if __name__ == "__main__":
    main()
