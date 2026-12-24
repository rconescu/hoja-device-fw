#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
lib=library/HOJA-LIB-RP2040
mkdir "$build/pico"
cat > "$build/pico/multicore.h" <<'STUB'
#define auto_init_mutex(name) static int name
#define mutex_enter_blocking(mutex) ((void)(mutex))
#define mutex_exit(mutex) ((void)(mutex))
STUB
sinput=$(find "$lib/external" -name sinput_lib_types.h -exec dirname {} \;)
clang -std=gnu11 -g -O1 -fsanitize=address,undefined -ffunction-sections -fdata-sections \
  -I "$build" -I rp2040/gcu_1 -I "$lib/include" -I "$lib/include/hal/rp2040" \
  -I "$lib/external/NS-LIB-HID/include" -I "$lib/external/NS2-LIB-HID/include" \
  -I "$lib/external/HHL-TINYUSB-DRIVERS/include" -I "$sinput" \
  tests/gcu-qualification/power.c "$lib/src/utilities/sysmon.c" \
  "$lib/src/drivers/battery/bq25180.c" -Wl,-dead_strip -o "$build/run"
for scenario in charge unplug rescue no-cable failed-read recovered-pmic; do
  "$build/run" "$scenario"
done
clang -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined -I "$lib/include" \
  tests/gcu-qualification/switch-reconnect-grace.c -o "$build/reconnect-grace"
"$build/reconnect-grace"
