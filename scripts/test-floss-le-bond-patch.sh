#!/bin/sh
set -eu

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
vendor="$root/library/HOJA-LIB-RP2040/external/floss"
base=02cd2e3a9a93a3ae9c731c7627510ad70e322efb
classic="$root/patches/floss/0001-classic-bond-durability.patch"
le="$root/patches/floss/0002-le-bond-durability.patch"
test_source="$root/tests/gcu-qualification/ble-config/le-bond-durability.c"

if [ "$(git -C "$vendor" rev-parse HEAD)" != "$base" ] ||
   [ "$(shasum -a 256 "$classic" | cut -d ' ' -f 1)" != 95ca12bf8138e60de0df2520784a971c1469f4f81f80677d0b37cdfe984daa05 ] ||
   [ "$(shasum -a 256 "$le" | cut -d ' ' -f 1)" != 4d8ca0cfcbc0c85da152ec57400cff4fcc706c282bdb5164156d47477362edd3 ]; then
    printf '%s\n' 'Pinned FLOSS source or patch changed; review before replaying.' >&2
    exit 1
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/gcu-floss-le.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
git clone -q --no-hardlinks "$vendor" "$tmp/source"
git -C "$tmp/source" -c advice.detachedHead=false checkout -q --detach "$base"
git -C "$tmp/source" apply --check "$classic"
git -C "$tmp/source" apply "$classic"
git -C "$tmp/source" apply --check "$le"
git -C "$tmp/source" apply "$le"

if [ "$(uname -s)" = Darwin ]; then
    dead_strip=-Wl,-dead_strip
else
    dead_strip=-Wl,--gc-sections
fi
build_test() {
    source=$1
    output=$2
    sanitizer=
    if [ "$source" != "$vendor" ]; then
        sanitizer=-fsanitize=address,undefined
    fi
    cc -std=c11 -O1 -g $sanitizer -ffunction-sections -fdata-sections -Wno-unused-function \
        -I"$source" -I"$source/include" -I"$source/src" -I"$source/src/le" \
        "$test_source" "$dead_strip" -o "$output"
}

# The unmodified stack must fail the injected storage-error assertion.
build_test "$vendor" "$tmp/baseline"
if (ulimit -c 0; "$tmp/baseline" > "$tmp/baseline.log" 2>&1); then
    printf '%s\n' 'Negative control unexpectedly passed.' >&2
    exit 1
fi
if ! grep -Fq 'smp_bond_save(&replacement) < 0' "$tmp/baseline.log"; then
    printf '%s\n' 'Negative control failed for an unrelated reason.' >&2
    exit 1
fi
build_test "$tmp/source" "$tmp/patched"
"$tmp/patched"

cmake -S "$tmp/source" -B "$tmp/build" -G Ninja -DFLOSS_BUILD_TESTS=ON >/dev/null
cmake --build "$tmp/build" --parallel 4 >/dev/null
FLOSS_TEST_QUIET=1 ctest --test-dir "$tmp/build" --output-on-failure -LE perf
