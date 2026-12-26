#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
build=${GCU_REPORT_GATE_BUILD:-$(git -C "$root" rev-parse --absolute-git-dir)/qualification/gcu03-report-gate}
mkdir -p "$build"
lib="$root/library/HOJA-LIB-RP2040"
python3 "$root/tests/gcu-qualification/extract-floss-hal-callbacks.py" \
    "$lib/src/hal/rp2040/bluetooth_hal_floss.c" _bt_hal_try_send > "$build/generated-floss-report-gate.inc"
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    -I"$build" -I"$lib/include" -I"$lib/external/floss/include" \
    "$root/tests/gcu-qualification/floss-report-gate.c" -o "$build/report-gate"
"$build/report-gate"
