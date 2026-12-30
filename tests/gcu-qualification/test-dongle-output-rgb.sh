#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
out=$(mktemp -d "${TMPDIR:-/tmp}/gcu-dongle-output-rgb.XXXXXX")
trap 'rm -rf "$out"' EXIT
lib=library/HOJA-LIB-RP2040
python3 tests/gcu-qualification/extract-floss-hal-callbacks.py \
  "$lib/src/hal/rp2040/bluetooth_hal_floss.c" \
  _bt_hal_dongle_tick > "$out/generated-dongle-output-rgb.inc"
clang -std=gnu11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I "$out" tests/gcu-qualification/dongle-output-rgb.c \
  rp2040/gcu_1/output_rgb_state.c -o "$out/test"
"$out/test"
