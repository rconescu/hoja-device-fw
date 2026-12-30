#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
build=$(mktemp -d "${TMPDIR:-/tmp}/leviathan-forget-callback.XXXXXX")
trap 'rm -r "$build"' EXIT
lib="$root/library/HOJA-LIB-RP2040"
python3 "$root/tests/gcu-qualification/extract-floss-hal-callbacks.py" \
    "$lib/src/hal/rp2040/bluetooth_hal_floss.c" \
    transport_bt_forget_host > "$build/production-forget.inc"
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    -I"$build" -I"$lib/include" -I"$lib/external/floss/include" \
    "$root/tests/gcu-qualification/host-forget-callback.c" \
    "$lib/src/utilities/console_hosts.c" -o "$build/host-forget"
"$build/host-forget"
