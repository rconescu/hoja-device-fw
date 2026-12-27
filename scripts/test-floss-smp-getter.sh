#!/bin/sh
set -eu
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
vendor="$root/library/HOJA-LIB-RP2040/external/floss"
base=02cd2e3a9a93a3ae9c731c7627510ad70e322efb
classic="$root/patches/floss/0001-classic-bond-durability.patch"
le="$root/patches/floss/0002-le-bond-durability.patch"
getter="$root/patches/floss/0003-smp-config-snapshot.patch"
if [ "$(git -C "$vendor" rev-parse HEAD)" != "$base" ] ||
   [ "$(shasum -a 256 "$classic" | cut -d ' ' -f 1)" != 95ca12bf8138e60de0df2520784a971c1469f4f81f80677d0b37cdfe984daa05 ] ||
   [ "$(shasum -a 256 "$le" | cut -d ' ' -f 1)" != 4d8ca0cfcbc0c85da152ec57400cff4fcc706c282bdb5164156d47477362edd3 ] ||
   [ "$(shasum -a 256 "$getter" | cut -d ' ' -f 1)" != 731c21b891c8249d08ac8c51e48fa39c7818771ec64fd27469b7b143d76a0e43 ]; then
    printf '%s\n' 'Pinned FLOSS source or SMP patch hash changed.' >&2
    exit 1
fi
temp=$(mktemp -d "${TMPDIR:-/tmp}/gcu-smp-getter.XXXXXX")
trap 'rm -rf "$temp"' EXIT HUP INT TERM
git clone -q --no-hardlinks "$vendor" "$temp/source"
git -C "$temp/source" -c advice.detachedHead=false checkout -q --detach "$base"
for patch in "$classic" "$le" "$getter"; do
    git -C "$temp/source" apply --check "$patch"
    git -C "$temp/source" apply "$patch"
done
FLOSS_SOURCE_OVERRIDE="$temp/source" GCU_SMP_GETTER_TEST=1 \
    "$root/experiments/secure-ble/test-hci-nonce-sim.sh"
cmake -S "$temp/source" -B "$temp/build" -G Ninja -DFLOSS_BUILD_TESTS=ON >/dev/null
cmake --build "$temp/build" --parallel 4 >/dev/null
FLOSS_TEST_QUIET=1 ctest --test-dir "$temp/build" --output-on-failure -LE perf
