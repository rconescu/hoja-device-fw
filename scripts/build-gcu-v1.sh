#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
work=${GCU_BUILD_DIR:-$(git -C "$root" rev-parse --absolute-git-dir)/gcu-v1-build}
bond_patch_mode=${GCU_FLOSS_BOND_DURABILITY:-0}
classic_delete_mode=${GCU_FLOSS_CLASSIC_DELETE_DURABILITY:-0}
le_bond_patch_mode=${GCU_FLOSS_LE_BOND_DURABILITY:-0}
smp_getter_mode=${GCU_FLOSS_SMP_CONFIG_GETTER:-0}
att_mtu_mode=${GCU_FLOSS_ATT_MTU_GUARD:-0}
secure_ble_mode=${GCU_SECURE_BLE_CONFIG:-0}
grip_trace_mode=${GCU_GRIP_TRACE:-OFF}
grip_shutdown_mode=${GCU_GRIP_SHUTDOWN:-OFF}
if [ "$grip_trace_mode" != OFF ] && [ "$grip_trace_mode" != ON ]; then
    printf '%s\n' 'GCU_GRIP_TRACE must be OFF or ON.' >&2
    exit 1
fi
if [ "$grip_shutdown_mode" != OFF ] && [ "$grip_shutdown_mode" != ON ]; then
    printf '%s\n' 'GCU_GRIP_SHUTDOWN must be OFF or ON.' >&2
    exit 1
fi
grip_channel_mode=OFF
if [ "$grip_trace_mode" = ON ] || [ "$grip_shutdown_mode" = ON ]; then
    grip_channel_mode=ON
fi
if [ "$bond_patch_mode" != 0 ] && [ "$bond_patch_mode" != 1 ]; then
    printf '%s\n' 'GCU_FLOSS_BOND_DURABILITY must be 0 or 1.' >&2
    exit 1
fi
if [ "$classic_delete_mode" != 0 ] && [ "$classic_delete_mode" != 1 ]; then
    printf '%s\n' 'GCU_FLOSS_CLASSIC_DELETE_DURABILITY must be 0 or 1.' >&2
    exit 1
fi
if [ "$le_bond_patch_mode" != 0 ] && [ "$le_bond_patch_mode" != 1 ]; then
    printf '%s\n' 'GCU_FLOSS_LE_BOND_DURABILITY must be 0 or 1.' >&2
    exit 1
fi
if [ "$smp_getter_mode" != 0 ] && [ "$smp_getter_mode" != 1 ]; then
    printf '%s\n' 'GCU_FLOSS_SMP_CONFIG_GETTER must be 0 or 1.' >&2
    exit 1
fi
if [ "$att_mtu_mode" != 0 ] && [ "$att_mtu_mode" != 1 ]; then
    printf '%s\n' 'GCU_FLOSS_ATT_MTU_GUARD must be 0 or 1.' >&2
    exit 1
fi
if [ "$secure_ble_mode" != 0 ] && [ "$secure_ble_mode" != 1 ]; then
    printf '%s\n' 'GCU_SECURE_BLE_CONFIG must be 0 or 1.' >&2
    exit 1
fi
if [ "$le_bond_patch_mode" = 1 ] && [ "$bond_patch_mode" != 1 ]; then
    printf '%s\n' 'LE bond durability requires the Classic bond patch.' >&2
    exit 1
fi
if [ "$classic_delete_mode" = 1 ] && [ "$bond_patch_mode" != 1 ]; then
    printf '%s\n' 'Classic delete durability requires the Classic bond patch.' >&2
    exit 1
fi
if [ "$smp_getter_mode" = 1 ] && [ "$le_bond_patch_mode" != 1 ]; then
    printf '%s\n' 'SMP config snapshot requires both bond durability patches.' >&2
    exit 1
fi
if [ "$secure_ble_mode" = 1 ] && [ "$smp_getter_mode" != 1 ]; then
    printf '%s\n' 'Secure BLE config requires all three pinned FLOSS patches.' >&2
    exit 1
fi
if [ "$att_mtu_mode" = 1 ] && [ "$secure_ble_mode" != 1 ]; then
    printf '%s\n' 'ATT MTU guard requires secure BLE config and its pinned patches.' >&2
    exit 1
fi
# Keep patched and stock objects apart even when the caller reuses GCU_BUILD_DIR.
if [ "$bond_patch_mode" = 1 ]; then
    work="$work/floss-bond-durability"
fi
if [ "$classic_delete_mode" = 1 ]; then
    work="$work/classic-delete-durability"
fi
if [ "$le_bond_patch_mode" = 1 ]; then
    work="$work/le-bond-durability"
fi
if [ "$smp_getter_mode" = 1 ]; then
    work="$work/smp-config-snapshot"
fi
if [ "$att_mtu_mode" = 1 ]; then
    work="$work/att-mtu-guard"
fi
if [ "$grip_channel_mode" = ON ]; then
    work="$work/grip-channel-events"
fi
mkdir -p "$work"
# CMake canonicalizes source paths on macOS (/tmp -> /private/tmp). Keep
# generated boot-image dependencies on the same spelling as their build rule.
work=$(cd "$work" && pwd -P)
library="$root/library/HOJA-LIB-RP2040"
library_source="$library"
if [ "$grip_channel_mode" = ON ] && [ "$bond_patch_mode" != 1 ]; then
    floss="$library/external/floss"
    if [ "$(git -C "$floss" rev-parse HEAD)" != 02cd2e3a9a93a3ae9c731c7627510ad70e322efb ]; then
        printf '%s\n' 'Pinned FLOSS source changed; review before building.' >&2
        exit 1
    fi
    library_source="$work/patched-library"
    mkdir -p "$library_source"
    rsync -a --delete --exclude='.git' "$library/" "$library_source/"
fi
if [ "$bond_patch_mode" = 1 ]; then
    floss="$library/external/floss"
    patch="$root/patches/floss/0001-classic-bond-durability.patch"
    base=02cd2e3a9a93a3ae9c731c7627510ad70e322efb
    expected_patch=95ca12bf8138e60de0df2520784a971c1469f4f81f80677d0b37cdfe984daa05
    if [ "$(git -C "$floss" rev-parse HEAD)" != "$base" ] ||
       [ "$(shasum -a 256 "$patch" | cut -d ' ' -f 1)" != "$expected_patch" ]; then
        printf '%s\n' 'Pinned FLOSS source or bond patch changed; review before building.' >&2
        exit 1
    fi
    library_source="$work/patched-library"
    mkdir -p "$library_source"
    rsync -a --delete --exclude='.git' "$library/" "$library_source/"
    git -C "$library_source/external/floss" apply --check "$patch"
    git -C "$library_source/external/floss" apply "$patch"
    if [ "$classic_delete_mode" = 1 ]; then
        delete_patch="$root/patches/floss/0004-classic-delete-durability.patch"
        delete_expected=d17f98ff13e7d3f6b49758a9a32bfda6ed4db7ca7505e30126f8c699b972751f
        if [ "$(shasum -a 256 "$delete_patch" | cut -d ' ' -f 1)" != "$delete_expected" ]; then
            printf '%s\n' 'Pinned Classic delete patch changed; review before building.' >&2
            exit 1
        fi
        git -C "$library_source/external/floss" apply --check "$delete_patch"
        git -C "$library_source/external/floss" apply "$delete_patch"
    fi
    if [ "$le_bond_patch_mode" = 1 ]; then
        le_patch="$root/patches/floss/0002-le-bond-durability.patch"
        le_expected=4d8ca0cfcbc0c85da152ec57400cff4fcc706c282bdb5164156d47477362edd3
        if [ "$(shasum -a 256 "$le_patch" | cut -d ' ' -f 1)" != "$le_expected" ]; then
            printf '%s\n' 'Pinned LE bond patch changed; review before building.' >&2
            exit 1
        fi
        git -C "$library_source/external/floss" apply --check "$le_patch"
        git -C "$library_source/external/floss" apply "$le_patch"
    fi
    if [ "$smp_getter_mode" = 1 ]; then
        getter_patch="$root/patches/floss/0003-smp-config-snapshot.patch"
        getter_expected=731c21b891c8249d08ac8c51e48fa39c7818771ec64fd27469b7b143d76a0e43
        if [ "$(shasum -a 256 "$getter_patch" | cut -d ' ' -f 1)" != "$getter_expected" ]; then
            printf '%s\n' 'Pinned SMP config snapshot patch changed; review before building.' >&2
            exit 1
        fi
        git -C "$library_source/external/floss" apply --check "$getter_patch"
        git -C "$library_source/external/floss" apply "$getter_patch"
    fi
    if [ "$att_mtu_mode" = 1 ]; then
        att_patch="$root/patches/floss/0005-att-negotiated-mtu.patch"
        att_expected=b6ec41aa908c5713566904ab176651d2fc6366ce0670811819f491309dd2b591
        if [ "$(shasum -a 256 "$att_patch" | cut -d ' ' -f 1)" != "$att_expected" ]; then
            printf '%s\n' 'Pinned ATT MTU patch changed; review before building.' >&2
            exit 1
        fi
        git -C "$library_source/external/floss" apply --check "$att_patch"
        git -C "$library_source/external/floss" apply "$att_patch"
    fi
fi
if [ "$grip_channel_mode" = ON ]; then
    trace_patch="$root/patches/floss/0006-grip-channel-trace.patch"
    trace_expected=7397872eff80fada229e34688aa5f569a97c83298febea62f709c6bb378b0724
    if [ "$(shasum -a 256 "$trace_patch" | cut -d ' ' -f 1)" != "$trace_expected" ]; then
        printf '%s\n' 'Pinned grip trace patch changed; review before building.' >&2
        exit 1
    fi
    git -C "$library_source/external/floss" apply --check "$trace_patch"
    git -C "$library_source/external/floss" apply "$trace_patch"
fi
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
    ln -s "$library_source" "$stage/library/HOJA-LIB-RP2040"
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
    -DHOJA_GCU_R4K_GRIP_SHUTDOWN="${GCU_GRIP_SHUTDOWN:-OFF}" \
    -DHOJA_GCU_R4K_GRIP_TRACE="${GCU_GRIP_TRACE:-OFF}" \
    -DHOJA_GCU_R4K_GRIP_VISUAL="${GCU_GRIP_VISUAL:-OFF}" \
    -DHOJA_GCU_R4K_SECURE_BLE_CONFIG="${GCU_SECURE_BLE_CONFIG:-OFF}" \
    -DHOJA_NS2_BLE_PROBE="${GCU_NS2_BLE_PROBE:-OFF}" \
    -DHOJA_NS2_USB_ENROLL="${GCU_NS2_USB_ENROLL:-OFF}" \
    -DHOJA_GCU_R4K_NATIVE_WAKE="${GCU_NATIVE_WAKE:-OFF}" \
    -DHOJA_GCU_R4K_POWERON_WAKE="${GCU_POWERON_WAKE:-OFF}" \
    -DHOJA_GCU_R4K_WAKE_WINDOW_MS="${GCU_WAKE_WINDOW_MS:-9000}" \
    -DHOJA_GCU_R4K_WAKE_EARLY_RGB="${GCU_WAKE_EARLY_RGB:-OFF}" \
    -DHOJA_GCU_R4K_STARTUP_GUARD="${GCU_STARTUP_GUARD:-OFF}" \
    -DHOJA_GCU_R4K_RGB_RULES="${GCU_RGB_RULES:-OFF}" \
    -DHOJA_GCU_R4K_OUTPUT_RGB="${GCU_OUTPUT_RGB:-OFF}" \
    -DHOJA_GCU_R4K_DISCONNECT_TIMEOUT="${GCU_DISCONNECT_TIMEOUT:-OFF}" \
    -DHOJA_GCU_R4K_PROGRAMMING_MODE="${GCU_PROGRAMMING_MODE:-OFF}" \
    -DHOJA_GCU_R4K_RGB_TELEMETRY="${GCU_RGB_TELEMETRY:-OFF}" \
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
    -DHOJA_GCU_R4K_STARTUP_PROFILES="${GCU_STARTUP_PROFILES:-OFF}" \
    -DHOJA_GCU_R4K_TURBO="${GCU_TURBO:-OFF}" \
    -DHOJA_GCU_R4K_FACE_SEQUENCE="${GCU_FACE_SEQUENCE:-OFF}" \
    -DHOJA_GCU_R4K_FACE_SEQUENCE_V5="${GCU_FACE_SEQUENCE_V5:-OFF}" \
    -DGCU_REPO_ROOT="$root" -DGCU_BUILD_ROOT="$work" \
    -DCMAKE_PROJECT_INCLUDE="$work/path-map.cmake" \
    -DPICOTOOL_GIT_BRANCH=a7eb3988f0645239185fadb4e25d8279478c2dbb \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5
cmake --build "$work/ninja" --target gcu_1 --parallel "${GCU_BUILD_JOBS:-4}"
python3 "$root/scripts/gcu-check-recovery-symbols.py" \
    "$stage/rp2040/gcu_1/build/gcu_1.elf"
python3 "$root/scripts/check-gcu-resource-budget.py" \
    --map "$stage/rp2040/gcu_1/build/gcu_1.elf.map" \
    --bin "$stage/builds/gcu_1/gcu_1.bin" \
    --manifest "$stage/builds/gcu_1/manifest.json"

printf '\nGCU 1 outputs are in %s\n' "$stage/builds/gcu_1"
