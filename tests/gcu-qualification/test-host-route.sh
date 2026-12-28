#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
build=${GCU_HOST_ROUTE_BUILD:-$(git -C "$root" rev-parse --absolute-git-dir)/qualification/gcu03-host-route}
mkdir -p "$build"
lib="$root/library/HOJA-LIB-RP2040"
python3 "$root/tests/gcu-qualification/extract-floss-hal-callbacks.py" \
    "$lib/src/hal/rp2040/bluetooth_hal_floss.c" \
    _bt_hal_is_stored_identity_valid _bt_hal_host_auto_stop \
    _bt_hal_host_auto_advance _bt_hal_host_page_tick \
    _bt_hal_host_auto_begin _bt_hal_call_timeout _bt_hal_reconnect_saved_host \
    transport_bt_host_paired > "$build/generated-floss-host-route.inc"
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    -I"$build" -I"$lib/include" -I"$lib/external/floss/include" \
    "$root/tests/gcu-qualification/floss-host-route.c" \
    "$lib/src/utilities/console_hosts.c" -o "$build/host-route"
"$build/host-route"
sh "$root/tests/gcu-qualification/test-autodetect-host-route.sh"
