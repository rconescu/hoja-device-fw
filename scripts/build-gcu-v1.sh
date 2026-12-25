#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
work=${GCU_BUILD_DIR:-$(git -C "$root" rev-parse --absolute-git-dir)/gcu-v1-build}
mkdir -p "$work"
work=$(cd "$work" && pwd)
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
if [ ! -L "$stage/recovery" ]; then
    ln -s "$root/recovery" "$stage/recovery"
fi

export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git -C "$root" show -s --format=%ct HEAD)}"
# FLOSS includes source filenames in its assertions. Keep those names the
# same in a checkout at any path and avoid embedding local usernames.
cat > "$work/path-map.cmake" <<'EOF'
add_compile_options(
    "-ffile-prefix-map=${GCU_REPO_ROOT}=hoja"
    "-ffile-prefix-map=${PICO_SDK_PATH}=pico-sdk"
    "-ffile-prefix-map=${GCU_BUILD_ROOT}=gcu-build"
)
EOF
cmake -S "$stage/rp2040" -B "$work/ninja" -G Ninja \
    -DPICO_SDK_PATH="$sdk" -DCMAKE_BUILD_TYPE=Release \
    -DHOJA_GCU_R4K_RECONNECT_GRACE="${GCU_RECONNECT_GRACE:-OFF}" \
    -DHOJA_NS2_BLE_PROBE="${GCU_NS2_BLE_PROBE:-OFF}" \
    -DHOJA_NS2_USB_ENROLL="${GCU_NS2_USB_ENROLL:-OFF}" \
    -DHOJA_GCU_R4K_NATIVE_WAKE="${GCU_NATIVE_WAKE:-OFF}" \
    -DHOJA_GCU_R4K_POWERON_WAKE="${GCU_POWERON_WAKE:-OFF}" \
    -DHOJA_GCU_R4K_WAKE_WINDOW_MS="${GCU_WAKE_WINDOW_MS:-9000}" \
    -DHOJA_GCU_R4K_WAKE_EARLY_RGB="${GCU_WAKE_EARLY_RGB:-OFF}" \
    -DHOJA_GCU_R4K_RGB_RULES="${GCU_RGB_RULES:-OFF}" \
    -DHOJA_GCU_R4K_HOST_CONFIG="${GCU_HOST_CONFIG:-OFF}" \
    -DHOJA_GCU_R4K_HOST_FORGET_SYNC="${GCU_HOST_FORGET_SYNC:-OFF}" \
    -DHOJA_GCU_R4K_HOST_CAPTURE="${GCU_HOST_CAPTURE:-OFF}" \
    -DHOJA_GCU_R4K_HOST_CONTROL="${GCU_HOST_CONTROL:-OFF}" \
    -DHOJA_GCU_R4K_HOST_SLOT_GUARD="${GCU_HOST_SLOT_GUARD:-OFF}" \
    -DHOJA_GCU_R4K_HOST_MANUAL="${GCU_HOST_MANUAL:-OFF}" \
    -DHOJA_GCU_R4K_HOST_AUTO="${GCU_HOST_AUTO:-OFF}" \
    -DHOJA_GCU_R4K_HOST_PROFILE="${GCU_HOST_PROFILE:-OFF}" \
    -DHOJA_GCU_R4K_PROFILE_SNAPSHOT="${GCU_PROFILE_SNAPSHOT:-OFF}" \
    -DHOJA_GCU_R4K_PROFILE_RESTORE="${GCU_PROFILE_RESTORE:-OFF}" \
    -DHOJA_GCU_R4K_TURBO="${GCU_TURBO:-OFF}" \
    -DHOJA_GCU_R4K_FACE_SEQUENCE="${GCU_FACE_SEQUENCE:-OFF}" \
    -DGCU_REPO_ROOT="$root" -DGCU_BUILD_ROOT="$work" \
    -DCMAKE_PROJECT_INCLUDE="$work/path-map.cmake" \
    -DPICOTOOL_GIT_BRANCH=a7eb3988f0645239185fadb4e25d8279478c2dbb \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5
cmake --build "$work/ninja" --target gcu_1 --parallel "${GCU_BUILD_JOBS:-4}"

printf '\nGCU 1 outputs are in %s\n' "$stage/builds/gcu_1"
