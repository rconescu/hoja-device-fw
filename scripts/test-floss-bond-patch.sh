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
