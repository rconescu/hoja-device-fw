#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
out_dir=$(mktemp -d "${TMPDIR:-/tmp}/gcu-ble-store.XXXXXX")
trap 'rm -rf "$out_dir"' EXIT
lib=library/HOJA-LIB-RP2040
case "$(uname -s)" in
  Darwin) gc_flag=-Wl,-dead_strip ;;
  Linux) gc_flag=-Wl,--gc-sections ;;
  *) echo 'Unsupported host for BLE token fault test' >&2; exit 2 ;;
esac
for name in token_store floss_store; do
  clang -std=gnu11 -g -O1 -Wall -Wextra -fsanitize=address,undefined \
    -ffunction-sections -fdata-sections -DHOJA_BT_FLOSS=1 \
    -I tests/gcu-qualification/ble-config/stubs -I rp2040/gcu_1 \
    -I "$lib/include" -I "$lib/include/hal/rp2040" \
    -I "$lib/external/floss/include" \
    -I "$lib/external/NS-LIB-HID/include" \
    -I "$lib/external/NS2-LIB-HID/include" \
    -I "$lib/external/SINPUT-LIB-HID/include" \
    "tests/gcu-qualification/ble-config/${name}_test.c" \
    "$gc_flag" -o "$out_dir/$name"
  "$out_dir/$name"
done
printf '%s\n' 'Production BLE token and virtual-flash rollback paths passed.'
