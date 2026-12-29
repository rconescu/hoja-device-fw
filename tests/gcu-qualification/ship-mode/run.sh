#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)
output=$(mktemp)
trap 'rm -f "$output"' EXIT
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I"$root/tests/gcu-qualification/ship-mode/stubs" \
  -I"$root/library/HOJA-LIB-RP2040/include" \
  "$root/tests/gcu-qualification/ship-mode/ship_mode.c" -o "$output"
UBSAN_OPTIONS=halt_on_error=1 "$output"
