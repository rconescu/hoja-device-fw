#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
vendor="$root/library/HOJA-LIB-RP2040/external/floss"
base=02cd2e3a9a93a3ae9c731c7627510ad70e322efb
patch="$root/patches/floss/0001-classic-bond-durability.patch"

if [ "$(git -C "$vendor" rev-parse HEAD)" != "$base" ]; then
    printf '%s\n' 'Pinned FLOSS revision changed; review the patch before replaying it.' >&2
    exit 1
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/gcu-floss-bond.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
git clone -q --no-hardlinks "$vendor" "$tmp/source"
git -C "$tmp/source" -c advice.detachedHead=false checkout -q --detach "$base"
git -C "$tmp/source" apply --check "$patch"
git -C "$tmp/source" apply "$patch"
cmake -S "$tmp/source" -B "$tmp/build" -G Ninja -DFLOSS_BUILD_TESTS=ON >/dev/null
cmake --build "$tmp/build" --parallel 4 >/dev/null
FLOSS_TEST_QUIET=1 ctest --test-dir "$tmp/build" --output-on-failure -LE perf
GCU_FLOSS_TEST_SOURCE="$tmp/source" GCU_FLOSS_TEST_BUILD="$tmp/gcu-host-sweep" \
    sh "$root/tests/gcu-qualification/run-floss-host-sweep.sh"
python3 "$root/tests/gcu-qualification/extract-floss-hal-callbacks.py" \
    "$root/library/HOJA-LIB-RP2040/src/hal/rp2040/bluetooth_hal_floss.c" \
    > "$tmp/gcu-host-sweep/generated-floss-hal-callbacks.inc"
cc -std=c11 -Wall -Wextra -Werror -Wno-unused-function \
    -I"$tmp/gcu-host-sweep" -I"$tmp/source/tests" -I"$tmp/source/include" \
    -I"$tmp/source/src" -I"$tmp/source/transport/sim" \
    -I"$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/floss-hal-callback.c" \
    "$root/library/HOJA-LIB-RP2040/src/utilities/console_hosts.c" \
    "$tmp/source/tests/floss_test.c" "$tmp/source/tests/test_hal.c" "$tmp/source/tests/test_common.c" \
    "$tmp/gcu-host-sweep/libfloss_sim.a" "$tmp/gcu-host-sweep/libfloss_h4.a" \
    "$tmp/gcu-host-sweep/libfloss.a" -o "$tmp/gcu-host-sweep/gcu-hal-callback"
FLOSS_TEST_QUIET=1 "$tmp/gcu-host-sweep/gcu-hal-callback"
