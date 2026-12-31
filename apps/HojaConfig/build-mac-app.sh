#!/bin/sh
set -eu

package_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
source_root=$(CDPATH= cd -- "$package_dir/../.." && pwd)
build_root=${LEVIATHAN_BUILD_ROOT:-"$HOME/Library/Caches/LeviathanBuild"}
mkdir -p "$build_root"
build_root=$(CDPATH= cd -- "$build_root" && pwd)
case "$build_root/" in
  "$source_root/"*) echo 'Build output must be outside the source repository' >&2; exit 1 ;;
esac
case "$build_root" in
  /|"$HOME"|/Applications|"$HOME/Applications")
    echo 'Choose a dedicated external build directory' >&2; exit 1 ;;
esac
app_dir="$build_root/Leviathan.app"
scratch_dir="$build_root/swift"
dependency="$build_root/libusb-macos14"
source_archive="$package_dir/vendor/libusb-1.0.30.tar.bz2"
sign_identity=${LEVIATHAN_CODESIGN_IDENTITY:--}
expected_archive_sha=fea36f34f9156400209595e300840767ab1a385ede1dc7ee893015aea9c6dbaf
actual_archive_sha=$(shasum -a 256 "$source_archive" | awk '{print $1}')
if [ "$actual_archive_sha" != "$expected_archive_sha" ]; then
  echo 'Pinned libusb source archive failed SHA-256 verification' >&2
  exit 1
fi
# A Mac build must start without outputs from an earlier build. Keep the
# firmware qualification cache and private recovery package out of this scope.
rm -rf "$scratch_dir" "$app_dir" "$dependency"
rm -f "$build_root/build.log" "$build_root/tests.log"
build_complete=no
cleanup_failed_build() {
  if [ "$build_complete" != yes ]; then
    rm -rf "$scratch_dir" "$app_dir" "$dependency"
  fi
}
trap cleanup_failed_build EXIT
if [ ! -f "$dependency/install/lib/libusb-1.0.0.dylib" ]; then
  mkdir -p "$dependency/source" "$dependency/install"
  tar -xf "$source_archive" -C "$dependency/source"
  (
    cd "$dependency/source/libusb-1.0.30"
    env ac_cv_func_pipe2=no MACOSX_DEPLOYMENT_TARGET=14.0 \
      CFLAGS='-O2 -mmacosx-version-min=14.0' \
      LDFLAGS='-mmacosx-version-min=14.0' \
      ./configure --prefix="$dependency/install" --disable-static
    make -j4
    make install
  )
fi
export PKG_CONFIG_PATH="$dependency/install/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
swift build --package-path "$package_dir" --scratch-path "$scratch_dir" --configuration release --product HojaConfigMac
binary_dir=$(swift build --package-path "$package_dir" --scratch-path "$scratch_dir" --configuration release --show-bin-path)
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Frameworks" "$app_dir/Contents/Resources"
cp "$package_dir/Info-macOS.plist" "$app_dir/Contents/Info.plist"
cp "$binary_dir/HojaConfigMac" "$app_dir/Contents/MacOS/HojaConfigMac"
cp "$package_dir/Sources/HojaConfigApple/Resources/Leviathan/Color/Mac/Leviathan.icns" \
  "$app_dir/Contents/Resources/Leviathan.icns"
cp "$package_dir/Sources/HojaConfigApple/Resources/Leviathan/Type/OFL.txt" \
  "$app_dir/Contents/Resources/Jost-OFL.txt"
cp -R "$binary_dir/HojaConfig_HojaConfigApple.bundle" "$app_dir/Contents/Resources/"
cp "$dependency/install/lib/libusb-1.0.0.dylib" "$app_dir/Contents/Frameworks/"
cp "$dependency/source/libusb-1.0.30/COPYING" "$app_dir/Contents/Resources/libusb-LICENSE.txt"
if [ -z "$(git -C "$source_root" status --porcelain)" ]; then
  git -C "$source_root" rev-parse HEAD > "$app_dir/Contents/Resources/Leviathan-Source-Revision.txt"
else
  printf 'UNCOMMITTED\n' > "$app_dir/Contents/Resources/Leviathan-Source-Revision.txt"
fi
linked_libusb=$(otool -L "$app_dir/Contents/MacOS/HojaConfigMac" | awk '/libusb-1.0.0.dylib/ {print $1; exit}')
if [ -z "$linked_libusb" ]; then
  echo 'Mac app has no libusb dependency to bundle' >&2
  exit 1
fi
install_name_tool -change "$linked_libusb" \
  '@executable_path/../Frameworks/libusb-1.0.0.dylib' \
  "$app_dir/Contents/MacOS/HojaConfigMac"
codesign --force --sign "$sign_identity" "$app_dir/Contents/Frameworks/libusb-1.0.0.dylib"
codesign --force --sign "$sign_identity" "$app_dir"
plutil -lint "$app_dir/Contents/Info.plist"
codesign --verify --deep --strict "$app_dir"
build_complete=yes
printf 'Built Mac configuration app: %s\n' "$app_dir"
