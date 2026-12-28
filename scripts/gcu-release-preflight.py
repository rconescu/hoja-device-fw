#!/usr/bin/env python3
"""Read-only GCU-R4K pair, backup and recovery preflight.

This is the verifier foundation for a unified installer. It has no flash/write
command and does not change controller configuration or pairing.
"""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import sys
import time


HEX_SHA256 = re.compile(r"[0-9a-f]{64}\Z")
ESP_OFFSETS = (0x1000, 0x8000, 0x10000)
CONFIG_SIZES = (64, 256, 1024, 256, 64, 32, 8, 64, 2048)
LEGACY_IMAGES_WITHOUT_OPTIONAL_RECORDS = {
    "installed-1798120004-b005": (
        1798120004, "0xB005", "ebeaaea5b786ecee15e2716be8bd8d123d44433b9d8e099d487c2edcc687f299",
        ("d8186d653259a8186810be0f0f0b10ee223340056b68d8c34bd09da3385bacaa",
         "7f00b6c042a89b15b0cac534f82ed988caf29278ff5700b0c511eb1b5bb7c820",
         "cc60e2b51cb346a74ec716528953878718b190a28862e9ad157172919550e790")),
    "original-1752900969-a02c": (
        1752900969, "0xA02C", "135945175484a5ab6da404d13a5ad7dfed7c6a85b87e7c1d1517fd69940fb76c",
        ("744fa7e92b2fafa618a065fe99cb7ee0c47b49c96e0e01ded266a60127e5775b",
         "5295e8c42d6fb5f95e4e8a185932c6191d27cfc5078322475347e40e71af815a",
         "b9415c4f977a2fc5411f1c6ef321a520107593c974c0130e4449b65da23f73dc")),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def safe_path(root, relative):
    require(isinstance(relative, str) and relative and not Path(relative).is_absolute(),
            "Expected a relative package path")
    parts = Path(relative).parts
    require(".." not in parts and "." not in parts, "Package path escapes its root")
    path = root
    for part in parts:
        path = path / part
        require(not path.is_symlink(), f"Symlink in package path: {relative}")
    require(path.resolve().is_relative_to(root.resolve()), "Package path escapes its root")
    return path


def verified_file(root, description):
    require(set(description) == {"path", "sha256"}, "Invalid artifact description")
    digest = description["sha256"]
    require(isinstance(digest, str) and HEX_SHA256.fullmatch(digest), "Invalid SHA-256 digest")
    path = safe_path(root, description["path"])
    require(path.is_file(), f"Missing artifact: {description['path']}")
    checksum = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(65536), b""):
            checksum.update(chunk)
    actual = checksum.hexdigest()
    require(actual == digest, f"Artifact integrity failed: {description['path']}")
    return path


def recovery_module(kit):
    # Do not execute Python from the package until its own checksum has been checked.
    # The manifest is verified against the outer compatibility manifest by the caller.
    entries = []
    for line in (kit / "SHA256SUMS").read_text().splitlines():
        parts = line.split("  ", 1)
        if len(parts) == 2 and parts[1] == "tools/recover.py":
            entries.append(parts[0])
    require(len(entries) == 1, "Recovery verifier is absent or duplicated in the manifest")
    path = verified_file(kit, {"path": "tools/recover.py", "sha256": entries[0]})
    spec = importlib.util.spec_from_file_location("gcu_kit_recover", path)
    require(spec is not None and spec.loader is not None, "Recovery verifier cannot be loaded")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def verify_private_calibration(root, entry):
    directory = safe_path(root, entry["directory"])
    verified_file(root, {"path": entry["directory"] + "/SHA256SUMS",
                         "sha256": entry["manifest_sha256"]})
    expected = {"analog.bin": 1024, "trigger.bin": 64, "imu.bin": 32}
    seen = set()
    for line in (directory / "SHA256SUMS").read_text().splitlines():
        parts = line.split("  ", 1)
        require(len(parts) == 2 and parts[1] in expected and parts[1] not in seen,
                "Invalid private calibration manifest")
        file = verified_file(root, {"path": entry["directory"] + "/" + parts[1],
                                    "sha256": parts[0]})
        require(file.stat().st_size == expected[parts[1]], "Invalid calibration block size")
        seen.add(parts[1])
    require(seen == set(expected), "Private calibration manifest is incomplete")


def verify_current_snapshot(root, entry):
    path = verified_file(root, {"path": entry["directory"] + "/manifest.json",
                                "sha256": entry["manifest_sha256"]})
    snapshot = json.loads(path.read_text())
    require(snapshot.get("schema") == 1 and snapshot.get("sizes") == list(CONFIG_SIZES) and
            type(snapshot.get("rp2040")) is int and type(snapshot.get("esp32")) is int,
            "Unexpected private configuration snapshot")
    require(isinstance(snapshot.get("sha256"), list) and len(snapshot["sha256"]) == 9,
            "Incomplete private configuration snapshot")
    for index, expected_size in enumerate(CONFIG_SIZES):
        block = verified_file(root, {"path": entry["directory"] + f"/block-{index}.bin",
                                     "sha256": snapshot["sha256"][index]})
        require(block.stat().st_size == expected_size, "Invalid private configuration block size")


def record_id_count(pair):
    """Declared capacity, or the minimum implied by older pair manifests."""
    if "record_id_count" in pair:
        return pair["record_id_count"]
    records = pair.get("optional_records", [])
    return 11 if "sequence-v1" in records else 10 if "turbo-v1" in records else 9


def verify_pair(root, pair, uf2_span):
    require({"name", "rp2040", "esp32"} <= set(pair) and
            set(pair) <= {"name", "rp2040", "esp32", "optional_records", "record_id_count"},
            "Invalid pair description")
    if "optional_records" in pair:
        records = pair["optional_records"]
        require(isinstance(records, list) and
                records == [name for name in ("hosts-v1", "rgb-v1", "rgb-v2", "turbo-v1", "sequence-v1")
                            if name in records] and
                not ("rgb-v1" in records and "rgb-v2" in records),
                "Invalid or duplicate optional record declaration")
    count = record_id_count(pair)
    require(type(count) is int and count in (9, 10, 11) and
            count >= (11 if "sequence-v1" in pair.get("optional_records", []) else
                      10 if "turbo-v1" in pair.get("optional_records", []) else 9),
            "Record ID capacity is invalid or below a declared optional record")
    rp = pair["rp2040"]
    radio = pair["esp32"]
    closed_case = {"app_binary", "installed_bootloader_sha256",
                   "reviewed_embedded_bootloader_sha256"}
    require(set(rp) in ({"version", "image"}, {"version", "image"} | closed_case) and
            type(rp["version"]) is int and
            rp["version"] > 0, "Invalid RP2040 identity")
    require(set(radio) == {"version", "segments"} and
            isinstance(radio["version"], str) and
            re.fullmatch(r"0x[0-9A-F]{4}", radio["version"]), "Invalid ESP32 identity")
    uf2 = verified_file(root, rp["image"])
    first, last = uf2_span(uf2)
    require(first == 0x10000000 and last <= 0x100EF000, "UF2 exceeds GCU-R4K application range")
    if closed_case <= set(rp):
        binary = verified_file(root, rp["app_binary"])
        require(0x8000 < binary.stat().st_size <= 0xEF000,
                "Closed-case RP2040 BIN exceeds the application slot")
        require(all(isinstance(rp[name], str) and HEX_SHA256.fullmatch(rp[name])
                    for name in ("installed_bootloader_sha256",
                                 "reviewed_embedded_bootloader_sha256")),
                "Closed-case bootloader compatibility hashes are invalid")
        spec = importlib.util.spec_from_file_location(
            "gcu_preflight_uf2_app", Path(__file__).with_name("gcu-uf2-app.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        binary_data = binary.read_bytes()
        module.application_from_uf2(
            uf2.read_bytes(), binary_data[:0x8000], exact_binary=binary_data,
            reviewed_target_bootloader_sha256=rp["reviewed_embedded_bootloader_sha256"])
    require(len(radio["segments"]) == len(ESP_OFFSETS), "Incomplete ESP32 image set")
    for index, (segment, offset) in enumerate(zip(radio["segments"], ESP_OFFSETS)):
        require(set(segment) == {"offset", "image"} and segment["offset"] == offset,
                "Unexpected ESP32 flash offset")
        image = verified_file(root, segment["image"])
        limit = ESP_OFFSETS[index + 1] if index + 1 < len(ESP_OFFSETS) else 0x800000
        require(0 < image.stat().st_size <= limit - offset,
                "ESP32 image exceeds flash bounds")


def verified_closed_case_application(root, pair, installed_bootloader):
    """Bind a reviewed pair's exact UF2/BIN to the live HOJA bootloader.

    This is a prewrite gate only. The running updater must still verify its
    protected regions and require separate owner consent before writing.
    """
    rp = pair["rp2040"]
    required = {"version", "image", "app_binary", "installed_bootloader_sha256",
                "reviewed_embedded_bootloader_sha256"}
    require(set(rp) == required, "Pair lacks reviewed closed-case application metadata")
    require(isinstance(installed_bootloader, bytes) and len(installed_bootloader) == 0x8000 and
            hashlib.sha256(installed_bootloader).hexdigest() ==
            rp["installed_bootloader_sha256"],
            "Live bootloader differs from the reviewed closed-case pair")
    uf2 = verified_file(root, rp["image"]).read_bytes()
    binary = verified_file(root, rp["app_binary"]).read_bytes()
    spec = importlib.util.spec_from_file_location(
        "gcu_preflight_uf2_app", Path(__file__).with_name("gcu-uf2-app.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    app = module.application_from_uf2(
        uf2, installed_bootloader, exact_binary=binary,
        reviewed_target_bootloader_sha256=rp["reviewed_embedded_bootloader_sha256"])
    require(0 < len(app) <= 0xEF000 - 0x8000,
            "Closed-case application exceeds the protected update slot")
    return app


def require_optional_declarations(pairs):
    for pair in pairs:
        if "optional_records" in pair:
            continue
        try:
            identity = (pair["rp2040"]["version"], pair["esp32"]["version"],
                        pair["rp2040"]["image"]["sha256"],
                        tuple(item["image"]["sha256"] for item in pair["esp32"]["segments"]))
            legacy = LEGACY_IMAGES_WITHOUT_OPTIONAL_RECORDS.get(pair["name"])
        except (KeyError, TypeError):
            raise ValueError("Every new pair must declare optional_records") from None
        require(identity == legacy, "Every new pair must declare optional_records")


def verify_manifest(root, manifest):
    require(set(manifest) == {"schema", "hardware", "pairs", "recovery", "private_calibration",
                              "private_configuration"}, "Unexpected compatibility manifest fields")
    require(manifest["schema"] == 1 and manifest["hardware"] == "GCU-R4K",
            "Unsupported compatibility manifest")
    # The existing v1 package predates optional records. A new firmware pair
    # must declare them explicitly; absence cannot silently skip their backup.
    recovery = manifest["recovery"]
    require(set(recovery) == {"directory", "manifest_sha256"}, "Invalid recovery reference")
    kit = safe_path(root, recovery["directory"])
    verified_file(root, {"path": recovery["directory"] + "/SHA256SUMS",
                         "sha256": recovery["manifest_sha256"]})
    module = recovery_module(kit)
    kit_files = module.verify(kit)
    require(isinstance(manifest["pairs"], list) and manifest["pairs"], "No compatible pairs")
    require_optional_declarations(manifest["pairs"])
    names = set()
    for pair in manifest["pairs"]:
        require(isinstance(pair.get("name"), str) and pair["name"] not in names,
                "Invalid or duplicate pair name")
        names.add(pair["name"])
        verify_pair(root, pair, module.uf2_span)
    verify_private_calibration(root, manifest["private_calibration"])
    verify_current_snapshot(root, manifest["private_configuration"])
    return kit_files


def read_device_snapshot(root, manifest, pair_name):
    pair = next((p for p in manifest["pairs"] if p["name"] == pair_name), None)
    require(pair is not None, "Unknown pair")
    stock = (pair["rp2040"]["version"] == 1752900969 and
             pair["esp32"]["version"] == "0xA02C")
    name = b"GCU-R4K" if stock else b"GCU 1"
    kit = safe_path(root, manifest["recovery"]["directory"])
    sys.path.insert(0, str(kit / "tools"))
    from calibration import READ_CONFIG, READ_STATIC, StockUSB, read_block
    with StockUSB((name.decode("ascii"),)) as pad:
        identity = read_block(pad, READ_STATIC, 0, 802)
        version = int.from_bytes(identity[704:708], "little")
        radio_data = read_block(pad, READ_STATIC, 6, 5 if stock else 63)
        radio = int.from_bytes(radio_data[:2] if stock else radio_data[25:27], "little")
        if stock and radio in (0, 0xFFFF):
            # The stock baseband can still be exiting its ROM session on the
            # first static query. The verified recovery kit makes this same
            # bounded second read; do not accept an unknown radio version.
            time.sleep(0.1)
            radio_data = read_block(pad, READ_STATIC, 6, 5)
            radio = int.from_bytes(radio_data[:2], "little")
        require(identity[:16].split(b"\0", 1)[0] == name and
                version == pair["rp2040"]["version"] and
                radio == int(pair["esp32"]["version"], 16),
                "Attached controller firmware does not match the selected pair")
        first = [read_block(pad, READ_CONFIG, i, size) for i, size in enumerate(CONFIG_SIZES)]
        second = [read_block(pad, READ_CONFIG, i, size) for i, size in enumerate(CONFIG_SIZES)]
        require(first == second, "Configuration changed during read-only preflight")
    return version, radio, first


def device_readonly(root, manifest, pair_name):
    version, radio, _ = read_device_snapshot(root, manifest, pair_name)
    print(f"Read-only device check: GCU-R4K hardware, RP2040 {version}, ESP32 0x{radio:04X}; "
          "nine active configuration blocks read consistently. No device write requested.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--device-readonly", metavar="PAIR_NAME")
    args = parser.parse_args()
    root = args.package_root.resolve()
    require(root.is_dir() and not args.package_root.is_symlink(), "Package root is missing")
    require(args.manifest.is_file() and not args.manifest.is_symlink(), "Manifest is missing")
    manifest = json.loads(args.manifest.read_text())
    count = verify_manifest(root, manifest)
    print(f"Verified {len(manifest['pairs'])} compatible firmware pairs, {count} recovery files, "
          "private calibration and nine active configuration blocks. No flash operation exists here.")
    if args.device_readonly:
        device_readonly(root, manifest, args.device_readonly)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"Preflight stopped: {error}")
