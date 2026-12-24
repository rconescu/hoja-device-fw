#!/bin/sh
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
output_dir="${1:-$script_dir/../GCU-R4K-Local}"
app_name="GC Ultimate BLE Check.app"
mkdir -p "$output_dir"

build_dir=$(mktemp -d "$output_dir/.gcu-ble-app.XXXXXXXX")
trap 'rm -rf "$build_dir"' EXIT
temp_app="$build_dir/$app_name"
mkdir -p "$temp_app/Contents/MacOS"
cp "$script_dir/gcu-ble-check.Info.plist" "$temp_app/Contents/Info.plist"
/usr/bin/plutil -lint "$temp_app/Contents/Info.plist"
/usr/bin/xcrun swiftc "$script_dir/scan-gcu-ble.swift" -o "$temp_app/Contents/MacOS/GC Ultimate BLE Check"
/usr/bin/codesign --sign - "$temp_app"
/usr/bin/codesign --verify --strict "$temp_app"

target="$output_dir/$app_name"
if [ -e "$target" ]; then
    printf 'Move the existing %s before rebuilding.\n' "$target" >&2
    exit 1
fi
mv "$temp_app" "$target"
printf 'Built %s\n' "$target"
