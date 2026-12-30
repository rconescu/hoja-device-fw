#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
clang -std=c11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-chord.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_chord.c" \
    -o "$tmp/chord"
"$tmp/chord"
clang -std=c11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-mode.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_chord.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_mode.c" \
    -o "$tmp/mode"
"$tmp/mode"
