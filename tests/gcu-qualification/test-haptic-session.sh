#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
out=$(mktemp -d "${TMPDIR:-/tmp}/gcu-haptic-session.XXXXXX")
trap 'rm -rf "$out"' EXIT
lib=library/HOJA-LIB-RP2040
python3 tests/gcu-qualification/extract-haptic-commands.py \
  "$lib/src/devices/haptics.c" > "$out/generated-haptic-commands.inc"
clang -std=gnu11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I "$out" -I "$lib/include" \
  tests/gcu-qualification/haptic-session.c -o "$out/test"
"$out/test"
