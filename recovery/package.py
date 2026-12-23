#!/usr/bin/env python3
"""Assemble the R4K deployment and recovery archives from already built files."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import zipfile

from recover import verify

SOURCE = Path(__file__).resolve().parent.parent
VENDOR = {
    "gcu-r4k-installed-release": ("manifest.json", "gcu_r4k.uf2", "gcu_r4k.bin"),
    "gcu-1": ("manifest.json", "gcu_1.uf2", "gcu_1.bin"),
    "esp32-installed-release": ("manifest.json", "bootloader.bin", "partition-table.bin", "ESP32.bin"),
    "esp32-bridge": ("manifest.json", "bootloader.bin", "partition-table.bin", "hoja_hci_bridge.bin"),
}


def vcs(*args):
    return subprocess.check_output(["git", "-C", str(SOURCE), *args], text=True).strip()


def vendor_images(root, stock):
    for folder, files in VENDOR.items():
        dest = root / folder
        dest.mkdir()
        receipt = stock / folder / "provenance.json"
        provenance = json.loads(receipt.read_text())
        if set(provenance) != set(files):
            raise ValueError(f"Incomplete vendor provenance for {folder}")
        for name in files:
            origin = stock / folder / name
            if hashlib.sha256(origin.read_bytes()).hexdigest() != provenance[name]["sha256"]:
                raise ValueError(f"Vendor file differs from recorded image: {folder}/{name}")
            shutil.copy2(origin, dest / name)
        shutil.copy2(receipt, dest / receipt.name)


def write_integrity_manifest(root):
    files = sorted(p for p in root.rglob("*") if p.is_file() and p.name != "SHA256SUMS")
    sums = [(hashlib.sha256(p.read_bytes()).hexdigest(), p.relative_to(root).as_posix()) for p in files]
    manifest = root / "SHA256SUMS"
    manifest.write_text("".join(f"{sha}  {name}\n" for sha, name in sums))
    verify(root)
    return files, manifest, sums


def archive(root, output):
    files, manifest, sums = write_integrity_manifest(root)
    pending = output.with_suffix(".zip.tmp")
    with zipfile.ZipFile(pending, "w", zipfile.ZIP_DEFLATED) as bundle:
        for file in (*files, manifest):
            bundle.write(file, file.relative_to(root.parent))
    with zipfile.ZipFile(pending) as bundle:
        if bundle.testzip() or any(hashlib.sha256(bundle.read(f"{root.name}/{name}")).hexdigest() != sha
                                   for sha, name in sums):
            raise ValueError("ZIP validation failed")
    pending.replace(output)
    print(hashlib.sha256(output.read_bytes()).hexdigest(), output)


def add_macos_runtime(root, runtime):
    target = root / "runtime"
    shutil.copytree(runtime, target, symlinks=True, ignore=shutil.ignore_patterns("__pycache__"))
    subprocess.run([str(target / "bin/python3.13"), "-E", "-s", "-B", "-m", "pip",
                    "--isolated", "--disable-pip-version-check", "install", "--no-index",
                    "--no-compile", "--find-links", str(root / "wheels"),
                    "--target", str(target / "lib/python3.13/site-packages"),
                    "esptool==4.14.0", "pyusb==1.3.1"], check=True)
    shutil.rmtree(root / "wheels")
    shutil.copy2(SOURCE / "recovery/Recover.command", root)
    for name in ("launch.py", "esp_usb.py", "test_launch.py"):
        shutil.copy2(SOURCE / "recovery" / name, root / "tools")
    shutil.copytree(SOURCE / "recovery/ch340", root / "tools/ch340",
                    ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copy2(SOURCE / "docs/qualification/recovery-owner.md", root / "README.md")


def portable_archive(root, output):
    write_integrity_manifest(root)
    with tempfile.TemporaryDirectory(dir=output.parent) as check_dir:
        pending = Path(check_dir) / output.name
        with tarfile.open(pending, "w:gz") as bundle:
            bundle.add(root, arcname=root.name)
        with tarfile.open(pending) as bundle:
            bundle.extractall(check_dir, filter="data")
        verify(Path(check_dir) / root.name)
        pending.replace(output)
    print(hashlib.sha256(output.read_bytes()).hexdigest(), output.name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("stock", "ram-uf2", "candidate", "wheels", "libusb", "libusb-license", "results", "output"):
        parser.add_argument(f"--{name}", type=Path, required=True)
    parser.add_argument("--macos-runtime", type=Path,
                        help="Portable CPython 3.13 for Apple Silicon, enabling standalone recovery")
    parser.add_argument("--firmware-source", help="Source commit for the existing firmware binaries")
    parser.add_argument("--standby-uf2", type=Path, help="Optional SRAM-only standby diagnostic for the macOS kit")
    args = parser.parse_args()
    if args.standby_uf2 and not args.macos_runtime:
        parser.error("--standby-uf2 requires --macos-runtime")
    args.output.mkdir(parents=True, exist_ok=True)
    revision = vcs("rev-parse", "HEAD")
    submodules = {parts[1]: parts[0].lstrip("-+U") for line in vcs("submodule", "status", "--recursive").splitlines()
                  if (parts := line.split())}
    pins = {
        "device_firmware": args.firmware_source or revision,
        "qualification_source": revision,
        "submodules": submodules,
        "recovery_board_layout": "e276dd94d4207267c65aa9eff676fd22339c4b12",
        "esp32_bridge": "e2e9f03fe4edaf882eceaa3e4e05a7398c9f348e",
        "esp32_idf": "a4fee7a64c90a148faa2446fe7c4e5fa07d942b5",
        "pico_sdk": "a1438dff1d38bd9c65dbd693f0e5db4b9ae91779",
        "picotool": "a7eb3988f0645239185fadb4e25d8279478c2dbb",
        "arm_gnu": "15.3.Rel2",
        "build_epoch": json.loads((args.candidate / "manifest.json").read_text())["fw_version"],
        "physical_status": "Candidate execution and ROM qualification were offline. See the stock USB qualification separately.",
    }

    with tempfile.TemporaryDirectory(dir=args.output) as stage:
        common = Path(stage) / "GCU-R4K-Recovery"
        common.mkdir()
        vendor_images(common, args.stock)
        ram = common / "ram-recovery"
        ram.mkdir()
        shutil.copy2(args.ram_uf2, ram / "gcu-r4k-radio-recovery.uf2")
        tools = common / "tools"
        tools.mkdir()
        for name in ("setup-tools.sh", "recover.py", "calibration.py", "test_recovery.py"):
            shutil.copy2(SOURCE / "recovery" / name, tools / name)
        shutil.copy2(args.libusb, tools / "libusb-1.0.0.dylib")
        shutil.copy2(args.libusb_license, tools / "libusb-COPYING.txt")
        wheels = common / "wheels"
        wheels.mkdir()
        for wheel in sorted(args.wheels.glob("*.whl")):
            shutil.copy2(wheel, wheels / wheel.name)
        (common / "source-revisions.json").write_text(json.dumps(pins, indent=2) + "\n")
        shutil.copy2(args.results, common / "offline-test-results.txt")
        shutil.copy2(SOURCE / "docs/gcu-v1-recovery.md", common / "README.md")
        if args.macos_runtime:
            add_macos_runtime(common, args.macos_runtime.resolve())
            portable_archive(common, args.output / f"GCU-R4K-Recovery-{revision[:7]}.tar.gz")
        else:
            archive(common, args.output / f"GCU-R4K-Recovery-{revision[:7]}.zip")

        integrated = Path(stage) / "GCU-R4K-Integrated"
        shutil.copytree(common, integrated, symlinks=True)
        shutil.copy2(SOURCE / "docs/gcu-v1-integrated.md", integrated / "README.md")
        shutil.copy2(SOURCE / "docs/gcu-v1-recovery.md", integrated / "gcu-v1-recovery.md")
        if args.macos_runtime:
            shutil.copytree(SOURCE / "docs/qualification", integrated / "qualification")
            shutil.copy2(common / "README.md", integrated / "RECOVERY-START-HERE.md")
        if args.standby_uf2:
            diagnostics = integrated / "diagnostics"
            diagnostics.mkdir()
            shutil.copy2(args.standby_uf2, diagnostics / "gcu-r4k-standby.uf2")
            shutil.copy2(SOURCE / "recovery/Diagnose.command", integrated)
            for name in ("diagnose.py", "test_diagnose.py"):
                shutil.copy2(SOURCE / "recovery" / name, integrated / "tools")
        rp2040 = integrated / "rp2040"
        rp2040.mkdir()
        for name in ("gcu_1.uf2", "gcu_1.bin", "manifest.json"):
            shutil.copy2(args.candidate / name, rp2040 / name)
        candidate_manifest = json.loads((rp2040 / "manifest.json").read_text())
        if hashlib.sha256((rp2040 / "gcu_1.bin").read_bytes()).hexdigest() != candidate_manifest["checksum"]:
            raise ValueError("Integrated BIN does not match its build manifest")
        if args.macos_runtime:
            portable_archive(integrated, args.output / f"GCU-R4K-Integrated-{revision[:7]}.tar.gz")
        else:
            archive(integrated, args.output / f"GCU-R4K-Integrated-{revision[:7]}.zip")


if __name__ == "__main__":
    main()
