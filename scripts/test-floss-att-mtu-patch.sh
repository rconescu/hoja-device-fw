#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
vendor="$root/library/HOJA-LIB-RP2040/external/floss"
base=02cd2e3a9a93a3ae9c731c7627510ad70e322efb
patch="$root/patches/floss/0005-att-negotiated-mtu.patch"
expected=c5ad6e3a0ecfd2fd5ef56a206d37187f47557322d16fc02fdd0a96f937de6aa1
if [ "$(git -C "$vendor" rev-parse HEAD)" != "$base" ] ||
   [ "$(shasum -a 256 "$patch" | cut -d ' ' -f 1)" != "$expected" ]; then
    printf '%s\n' 'Pinned FLOSS source changed; review the ATT patch.' >&2
    exit 1
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gcu-floss-att.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
git clone -q --no-hardlinks "$vendor" "$tmp/source"
git -C "$tmp/source" -c advice.detachedHead=false checkout -q --detach "$base"
git -C "$tmp/source" apply --check "$patch"
git -C "$tmp/source" apply "$patch"
cmake -S "$root/tests/gcu-qualification/ble-config/floss-att" -B "$tmp/build" -G Ninja \
    -DFLOSS_ROOT="$tmp/source" >/dev/null
cmake --build "$tmp/build" --parallel 4 >/dev/null
FLOSS_TEST_QUIET=1 "$tmp/build/gcu_floss_att_frame"
cmake -S "$tmp/source" -B "$tmp/full" -G Ninja -DFLOSS_BUILD_TESTS=ON >/dev/null
cmake --build "$tmp/full" --parallel 4 >/dev/null
FLOSS_TEST_QUIET=1 ctest --test-dir "$tmp/full" --output-on-failure -LE perf
