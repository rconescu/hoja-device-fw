#!/bin/sh
set -eu

package_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
app_dir="$package_dir/.build/HojaConfigMac.app"
swift build --package-path "$package_dir" --configuration release --product HojaConfigMac
binary_dir=$(swift build --package-path "$package_dir" --configuration release --show-bin-path)
rm -rf "$app_dir"
mkdir -p "$app_dir/Contents/MacOS"
cp "$package_dir/Info-macOS.plist" "$app_dir/Contents/Info.plist"
cp "$binary_dir/HojaConfigMac" "$app_dir/Contents/MacOS/HojaConfigMac"
codesign --force --sign - "$app_dir"
plutil -lint "$app_dir/Contents/Info.plist"
codesign --verify --strict "$app_dir"
printf 'Built Mac configuration app: %s\n' "$app_dir"
