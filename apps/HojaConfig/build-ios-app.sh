#!/bin/sh
set -eu

package_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
build_dir="$package_dir/.build/ios"
app_dir="$build_dir/HojaConfigIOS.app"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)

swift build --package-path "$package_dir" --scratch-path "$build_dir/swiftpm" \
    --configuration release --triple arm64-apple-ios17.0 --sdk "$sdk" \
    --product HojaConfigIOS
binary_dir=$(swift build --package-path "$package_dir" --scratch-path "$build_dir/swiftpm" \
    --configuration release --triple arm64-apple-ios17.0 --sdk "$sdk" --show-bin-path)

mkdir -p "$app_dir"
cp "$package_dir/Info-iOS.plist" "$app_dir/Info.plist"
cp "$binary_dir/HojaConfigIOS" "$app_dir/HojaConfigIOS"
plutil -lint "$app_dir/Info.plist"
file "$app_dir/HojaConfigIOS"
echo "Built unsigned iPhone app bundle: $app_dir"
echo "Device installation requires the owner's Apple development signing and on-device qualification."
