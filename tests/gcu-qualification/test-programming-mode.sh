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
    -DHOJA_GCU_R4K_PROGRAMMING_MODE=1 \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-mode.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_chord.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_mode.c" \
    -o "$tmp/mode"
"$tmp/mode"
clang -std=c11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-turbo-edit.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_turbo_edit.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/turbo.c" \
    -o "$tmp/turbo-edit"
"$tmp/turbo-edit"
clang -std=c11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
    -DHOJA_GCU_R4K_PROGRAMMING_MODE=1 -DHOJA_GCU_R4K_TURBO=1 \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-turbo-integration.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_chord.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_mode.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_turbo_edit.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/turbo.c" \
    -o "$tmp/turbo-integration"
"$tmp/turbo-integration"
clang -std=c11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-recorder.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_recorder.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/face_sequence.c" \
    -o "$tmp/recorder"
"$tmp/recorder"
clang -std=c11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
    -DHOJA_GCU_R4K_PROGRAMMING_MODE=1 -DHOJA_GCU_R4K_FACE_SEQUENCE=1 \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-macro-integration.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_chord.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_mode.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_recorder.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/face_sequence.c" \
    -o "$tmp/macro-integration"
"$tmp/macro-integration"
clang -std=c11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
    -DHOJA_GCU_R4K_PROGRAMMING_MODE=1 \
    -I "$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/programming-remap-integration.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_chord.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/programming_mode.c" \
    -o "$tmp/remap-integration"
"$tmp/remap-integration"
