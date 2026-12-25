#!/usr/bin/env python3
"""Read all nine GCU-R4K configuration blocks into a private, verified Mac folder.

No controller write commands are used. Do not publish the output: it may contain
calibration, console addresses, pairing material and personal preferences.
"""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile


def preflight_module():
    path = Path(__file__).with_name("gcu-release-preflight.py")
    spec = importlib.util.spec_from_file_location("gcu_release_preflight", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def snapshot_manifest(blocks, version, radio, sizes):
    if len(blocks) != len(sizes) or any(len(block) != size for block, size in zip(blocks, sizes)):
        raise ValueError("Incorrect configuration block count or size")
    return {"schema": 1, "rp2040": version, "esp32": radio,
            "sizes": list(sizes),
            "sha256": [hashlib.sha256(block).hexdigest() for block in blocks]}


def checkout_root_for(script_path):
    for directory in Path(script_path).resolve().parents:
        if (directory / ".git").exists():
            return directory
    return None


def private_destination_allowed(destination, package_root, checkout_root):
    destination = Path(destination).resolve()
    package_root = Path(package_root).resolve()
    if checkout_root is None:
        return True  # A standalone copied package has no public checkout to protect.
    checkout_root = Path(checkout_root).resolve()
    return (not destination.is_relative_to(checkout_root) or
            (package_root != checkout_root and destination.is_relative_to(package_root)))


def write_private_snapshot(destination, blocks, version, radio, sizes):
    manifest = snapshot_manifest(blocks, version, radio, sizes)
    destination = Path(destination)
    parent = destination.parent
    if parent.is_symlink() or not parent.is_dir() or destination.exists() or destination.is_symlink():
        raise ValueError("Choose a new snapshot name in an existing private directory")
    old_umask = os.umask(0o077)
    try:
        temporary = Path(tempfile.mkdtemp(prefix=".gcu-snapshot-", dir=parent))
    finally:
        os.umask(old_umask)
    try:
        for index, data in enumerate(blocks):
            path = temporary / f"block-{index}.bin"
            with path.open("xb") as output:
                os.chmod(path, 0o600)
                output.write(data)
                output.flush()
                os.fsync(output.fileno())
        path = temporary / "manifest.json"
        with path.open("x") as output:
            os.chmod(path, 0o600)
            json.dump(manifest, output, indent=2)
            output.write("\n")
            output.flush()
            os.fsync(output.fileno())
        verify_private_snapshot(temporary, sizes)
        os.rename(temporary, destination)
        return destination
    except Exception:
        shutil.rmtree(temporary)
        raise


def verify_private_snapshot(directory, sizes):
    directory = Path(directory)
    if directory.is_symlink():
        raise ValueError("Snapshot directory is a symlink")
    path = directory / "manifest.json"
    if path.is_symlink():
        raise ValueError("Snapshot manifest is a symlink")
    manifest = json.loads(path.read_text())
    if set(manifest) != {"schema", "rp2040", "esp32", "sizes", "sha256"} or \
            manifest["schema"] != 1 or manifest["sizes"] != list(sizes) or \
            len(manifest["sha256"]) != len(sizes):
        raise ValueError("Invalid private snapshot manifest")
    for index, (size, digest) in enumerate(zip(sizes, manifest["sha256"])):
        path = directory / f"block-{index}.bin"
        if path.is_symlink():
            raise ValueError("Snapshot block is a symlink")
        data = path.read_bytes()
        if len(data) != size or hashlib.sha256(data).hexdigest() != digest:
            raise ValueError(f"Private snapshot block {index} failed integrity verification")
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--source-pair", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    preflight = preflight_module()
    root = args.package_root.resolve()
    preflight.require(root.is_dir() and not args.package_root.is_symlink(),
                      "Package root is missing or is a symlink")
    preflight.require(args.manifest.is_file() and not args.manifest.is_symlink(),
                      "Manifest is missing or is a symlink")
    manifest = json.loads(args.manifest.read_text())
    preflight.verify_manifest(root, manifest)
    preflight.require(private_destination_allowed(args.output, root, checkout_root_for(__file__)),
                      "Private snapshots inside this checkout must stay under the owner-local package")
    version, radio, blocks = preflight.read_device_snapshot(root, manifest, args.source_pair)
    output = write_private_snapshot(args.output, blocks, version, radio, preflight.CONFIG_SIZES)
    print(f"Read-only GCU snapshot verified: {output} (nine private blocks). "
          "Keep this folder outside public repositories.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"Snapshot stopped: {error}")
