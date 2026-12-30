#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
clang -std=c11 -O1 -g -pthread -fsanitize=address,undefined \
    "$root/tests/gcu-qualification/output-rgb-state.c" \
    "$root/rp2040/gcu_1/output_rgb_state.c" -o "$tmp/state"
"$tmp/state"
clang -std=c11 -O1 -g -pthread -fsanitize=address,undefined \
    -I "$root/library/HOJA-LIB-RP2040/include" -I "$root/rp2040/gcu_1" \
    "$root/tests/gcu-qualification/output-rgb-automation.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/turbo.c" \
    "$root/library/HOJA-LIB-RP2040/src/input/face_sequence.c" \
    "$root/rp2040/gcu_1/output_rgb_state.c" -o "$tmp/automation"
"$tmp/automation"
clang -std=c11 -O1 -g -pthread -fsanitize=thread \
    "$root/tests/gcu-qualification/output-rgb-state.c" \
    "$root/rp2040/gcu_1/output_rgb_state.c" -o "$tmp/state-tsan"
"$tmp/state-tsan"
clang -std=c11 -O1 -g -fsanitize=address,undefined \
    -I "$root/tests/gcu-qualification/output-rgb-test-include" \
    -I "$root/rp2040/gcu_1" \
    "$root/tests/gcu-qualification/output-rgb-render.c" \
    "$root/rp2040/gcu_1/output_rgb_render.c" \
    "$root/rp2040/gcu_1/output_rgb_state.c" -o "$tmp/render"
"$tmp/render"
sh "$root/tests/gcu-qualification/test-base-rgb-layout.sh"
sh "$root/tests/gcu-qualification/test-dongle-output-rgb.sh"
printf 'Output-reactive RGB host qualification: pass\n'
