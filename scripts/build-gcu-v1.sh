#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
work=$(git -C "$root" rev-parse --absolute-git-dir)/gcu-v1-build
library="$root/library/HOJA-LIB-RP2040"
: "${PICO_SDK_PATH:?Set PICO_SDK_PATH to a Pico SDK 2.2.0 checkout with TinyUSB and BTstack initialized}"
sdk=$(cd "$PICO_SDK_PATH" && pwd)

if [ ! -f "$library/external/NS-LIB-HID/CMakeLists.txt" ] ||
   [ ! -f "$library/external/NS2-LIB-HID/CMakeLists.txt" ]; then
    printf '%s\n' 'Initialize the firmware dependencies with git submodule update --init --recursive.' >&2
    exit 1
fi

# The vendor build writes timestamps and publication binaries in its source
# tree. Stage the board and CMake scripts so those files stay local.
stage="$work/source"
mkdir -p "$stage/rp2040" "$stage/scripts" "$stage/library"
cp -R "$root/rp2040/." "$stage/rp2040/"
cp -R "$root/scripts/." "$stage/scripts/"
if [ ! -L "$stage/library/HOJA-LIB-RP2040" ]; then
    ln -s "$library" "$stage/library/HOJA-LIB-RP2040"
fi

export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git -C "$root" show -s --format=%ct HEAD)}"
cmake -S "$stage/rp2040" -B "$work/ninja" -G Ninja \
    -DPICO_SDK_PATH="$sdk" -DCMAKE_BUILD_TYPE=Release \
    -DPICOTOOL_GIT_BRANCH=a7eb3988f0645239185fadb4e25d8279478c2dbb \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5
cmake --build "$work/ninja" --target gcu_1 --parallel "${GCU_BUILD_JOBS:-4}"

printf '\nGCU 1 outputs are in %s\n' "$stage/builds/gcu_1"
