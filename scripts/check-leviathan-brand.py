#!/usr/bin/env python3
"""Validate the supplied v2 art, platform catalogs and optional Mac bundle."""

import argparse
import hashlib
import json
import plistlib
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KIT = ROOT / "apps/HojaConfig/Sources/HojaConfigApple/Resources/Leviathan"
HASHES = ROOT / "docs/brand/asset-sha256.txt"


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as stream:
        header = stream.read(24)
    require(header[:8] == b"\x89PNG\r\n\x1a\n" and header[12:16] == b"IHDR",
            f"Invalid PNG: {path}")
    return struct.unpack(">II", header[16:24])


def check_assets() -> int:
    expected = {}
    for line in HASHES.read_text().splitlines():
        digest, name = line.split("  ", 1)
        require(name.startswith("./") and ".." not in Path(name).parts,
                f"Unsafe asset manifest path: {name}")
        expected[name[2:]] = digest
    found = {str(path.relative_to(KIT)) for path in KIT.rglob("*") if path.is_file()}
    require(found == set(expected), "Leviathan asset list differs from supplied v2 kit")
    for name, digest in expected.items():
        actual = hashlib.sha256((KIT / name).read_bytes()).hexdigest()
        require(actual == digest, f"Approved art changed: {name}")
    require((KIT / "Type/OFL.txt").is_file(), "Jost font license missing")
    for folder, idioms, count in [
        ("Color/Mac/AppIcon.appiconset", {"mac"}, 10),
        ("Color/iPhone/AppIcon.appiconset", {"iphone", "ios-marketing"}, 9),
    ]:
        catalog = KIT / folder
        images = json.loads((catalog / "Contents.json").read_text())["images"]
        require(len(images) == count, f"Incomplete icon catalog: {folder}")
        for image in images:
            require(image["idiom"] in idioms, f"Unexpected icon idiom: {folder}")
            points = int(image["size"].split("x")[0])
            scale = int(image["scale"][0])
            require(png_size(catalog / image["filename"]) ==
                    (points * scale, points * scale),
                    f"Wrong icon dimensions: {image['filename']}")
    require(png_size(KIT / "Color/PNG/Leviathan-Horizontal-On-Light.png")[0] > 800,
            "Approved wordmark missing")
    return len(found)


def check_plists() -> None:
    for platform, identifier, executable in [
        ("macOS", "com.rconescu.gcuconfig.macos", "HojaConfigMac"),
        ("iOS", "com.rconescu.gcuconfig.ios", "HojaConfigIOS"),
    ]:
        path = ROOT / f"apps/HojaConfig/Info-{platform}.plist"
        info = plistlib.loads(path.read_bytes())
        require(info["CFBundleIdentifier"] == identifier, "Legacy bundle ID changed")
        require(info["CFBundleExecutable"] == executable, "Legacy executable changed")
        require(info["CFBundleDisplayName"] == "Leviathan", "Visible app name missing")
        if platform == "macOS":
            require(info["CFBundleIconFile"] == "Leviathan.icns", "Mac icon not selected")


def check_app(app: Path) -> None:
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    require(info["CFBundleIdentifier"] == "com.rconescu.gcuconfig.macos",
            "Built app changed persistent identity")
    require(info["CFBundleName"] == "Leviathan", "Built app still has old name")
    icon = app / "Contents/Resources/Leviathan.icns"
    require(icon.read_bytes() == (KIT / "Color/Mac/Leviathan.icns").read_bytes(),
            "Built Dock icon differs from supplied v2 icon")
    resources = app / "Contents/Resources"
    require(any(resources.rglob("Leviathan-Horizontal-On-Light.png")),
            "Built app cannot load the approved light wordmark")
    require(any(resources.rglob("Jost_700Bold.ttf")), "Built app cannot load Jost")
    require(any(resources.rglob("OFL.txt")), "Built app lacks Jost license")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, help="Optional built Leviathan.app")
    args = parser.parse_args()
    count = check_assets()
    check_plists()
    if args.app:
        check_app(args.app)
    print(f"Verified {count} original Leviathan v2 assets, both platform catalogs and app identity")


if __name__ == "__main__":
    main()
