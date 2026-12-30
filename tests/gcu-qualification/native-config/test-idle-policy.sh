#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)
binary=$(mktemp "${TMPDIR:-/tmp}/gcu-idle-policy.XXXXXX")
trap 'rm -f "$binary"' EXIT
cc -std=c11 -Wall -Wextra -Werror -I"$root/rp2040/gcu_1" \
  -I"$root/library/HOJA-LIB-RP2040/include" \
  "$root/tests/gcu-qualification/native-config/test-idle-policy.c" -o "$binary"
"$binary"
printf 'GID1/GID2 C layout and policy cases passed\n'
