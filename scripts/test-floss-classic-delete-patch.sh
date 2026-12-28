#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
vendor="$root/library/HOJA-LIB-RP2040/external/floss"
base=02cd2e3a9a93a3ae9c731c7627510ad70e322efb
classic="$root/patches/floss/0001-classic-bond-durability.patch"
deletion="$root/patches/floss/0004-classic-delete-durability.patch"
if [ "$(git -C "$vendor" rev-parse HEAD)" != "$base" ] ||
   [ "$(shasum -a 256 "$classic" | cut -d ' ' -f 1)" != 95ca12bf8138e60de0df2520784a971c1469f4f81f80677d0b37cdfe984daa05 ] ||
   [ "$(shasum -a 256 "$deletion" | cut -d ' ' -f 1)" != d17f98ff13e7d3f6b49758a9a32bfda6ed4db7ca7505e30126f8c699b972751f ]; then
    printf '%s\n' 'Pinned FLOSS source or patch changed; review before replaying.' >&2
    exit 1
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gcu-floss-classic-delete.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
git clone -q --no-hardlinks "$vendor" "$tmp/source"
git -C "$tmp/source" -c advice.detachedHead=false checkout -q --detach "$base"
git -C "$tmp/source" apply --check "$classic"
git -C "$tmp/source" apply "$classic"
git -C "$tmp/source" apply --check "$deletion"
git -C "$tmp/source" apply "$deletion"
cmake -S "$tmp/source" -B "$tmp/build" -G Ninja -DFLOSS_BUILD_TESTS=ON >/dev/null
cmake --build "$tmp/build" --parallel 4 >"$tmp/build.log" 2>&1 || {
    tail -40 "$tmp/build.log" >&2
    exit 1
}
FLOSS_TEST_QUIET=1 ctest --test-dir "$tmp/build" --output-on-failure -LE perf
