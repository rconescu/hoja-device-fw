#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
build=$(mktemp -d "${TMPDIR:-/tmp}/gcu-autodetect-host-route.XXXXXX")
trap 'rm -rf "$build"' EXIT
lib="$root/library/HOJA-LIB-RP2040"
hal_source=${GCU_AUTODETECT_HAL_SOURCE:-$lib/src/hal/rp2040/bluetooth_hal_floss.c}
python3 "$root/tests/gcu-qualification/extract-floss-hal-callbacks.py" \
    "$hal_source" \
    _bt_hal_is_stored_identity_valid transport_bt_host_paired \
    > "$build/generated-hal-host-paired.inc"
python3 "$root/tests/gcu-qualification/extract-floss-hal-callbacks.py" \
    "$hal_source" \
    _bt_hal_host_auto_stop _bt_hal_host_auto_advance \
    _bt_hal_host_page_tick _bt_hal_host_auto_begin _bt_hal_call_done \
    > "$build/generated-hal-host-sweep.inc"
python3 "$root/tests/gcu-qualification/extract-floss-hal-callbacks.py" \
    "$lib/src/utilities/autodetect.c" \
    _switch_to _order_load _order_has _host_format _order_step \
    _dongle_carries _wireless_plan _order_walk autodetect_bt_calling \
    autodetect_bt_call_result autodetect_take_switch \
    > "$build/generated-autodetect-host-route.inc"
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    -I"$build" -I"$lib/include" -I"$lib/external/floss/include" \
    "$root/tests/gcu-qualification/autodetect-host-route.c" \
    "$lib/src/utilities/console_hosts.c" -o "$build/autodetect-host-route"
"$build/autodetect-host-route"
