#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
vendor="$root/library/HOJA-LIB-RP2040/external/floss"
base=02cd2e3a9a93a3ae9c731c7627510ad70e322efb
patch="$root/patches/floss/0005-att-negotiated-mtu.patch"
expected=b6ec41aa908c5713566904ab176651d2fc6366ce0670811819f491309dd2b591
if [ "$(git -C "$vendor" rev-parse HEAD)" != "$base" ] ||
   [ "$(shasum -a 256 "$patch" | cut -d ' ' -f 1)" != "$expected" ]; then
    printf '%s\n' 'Pinned FLOSS source changed; review the ATT patch.' >&2
    exit 1
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gcu-floss-att.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
git clone -q --no-hardlinks "$vendor" "$tmp/source"
git -C "$tmp/source" -c advice.detachedHead=false checkout -q --detach "$base"
cmake -S "$root/tests/gcu-qualification/ble-config/floss-att" -B "$tmp/before" -G Ninja \
    -DFLOSS_ROOT="$tmp/source" >/dev/null
cmake --build "$tmp/before" --parallel 4 >/dev/null
for control in face_frame_over_negotiated_mtu_rejected oversized_client_notification_dropped; do
    if FLOSS_TEST_QUIET=1 "$tmp/before/gcu_floss_att_frame" \
        "$control" >"$tmp/before.log" 2>&1; then
        printf '%s\n' "Unmodified FLOSS unexpectedly passed $control." >&2
        exit 1
    fi
    if ! grep -q "FAILED in $control" "$tmp/before.log"; then
        cat "$tmp/before.log" >&2
        exit 1
    fi
done
printf '%s\n' 'Unmodified FLOSS failed both expected over-MTU controls.'
git -C "$tmp/source" apply --check "$patch"
git -C "$tmp/source" apply "$patch"
cmake -S "$root/tests/gcu-qualification/ble-config/floss-att" -B "$tmp/build" -G Ninja \
    -DFLOSS_ROOT="$tmp/source" >/dev/null
cmake --build "$tmp/build" --parallel 4 >/dev/null
FLOSS_TEST_QUIET=1 "$tmp/build/gcu_floss_att_frame"
cmake -S "$tmp/source" -B "$tmp/full" -G Ninja -DFLOSS_BUILD_TESTS=ON >/dev/null
cmake --build "$tmp/full" --parallel 4 >/dev/null
FLOSS_TEST_QUIET=1 ctest --test-dir "$tmp/full" --output-on-failure -LE perf
