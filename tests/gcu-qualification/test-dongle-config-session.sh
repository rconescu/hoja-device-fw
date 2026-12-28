#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
out=$(mktemp -d "${TMPDIR:-/tmp}/gcu-dongle-session.XXXXXX")
trap 'rm -rf "$out"' EXIT
lib=library/HOJA-LIB-RP2040
python3 tests/gcu-qualification/extract-floss-hal-callbacks.py \
  "$lib/src/hal/rp2040/bluetooth_hal_floss.c" \
  dongle_api_gamepad_hook_config_rx dongle_api_gamepad_hook_app_unread \
  _bt_hal_dongle_task _bt_hal_dongle_sink_send_session \
  _bt_hal_dongle_sink_send_input_session > "$out/generated-dongle-config.inc"
clang -std=gnu11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I "$out" -I "$lib/include" \
  tests/gcu-qualification/dongle-config-session.c -o "$out/test"
"$out/test"
