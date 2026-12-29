#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
lib=library/HOJA-LIB-RP2040
sanitizer=${GCU_WEBUSB_SANITIZER:-address,undefined}
case "$sanitizer" in
  address,undefined|thread) ;;
  *) echo 'Unsupported WebUSB test sanitizer' >&2; exit 2 ;;
esac
mkdir "$build/pico"
cat > "$build/pico/multicore.h" <<'STUB'
#define auto_init_mutex(name) static int name
#define mutex_enter_blocking(mutex) ((void)(mutex))
#define mutex_exit(mutex) ((void)(mutex))
STUB
sinput=$(find "$lib/external" -name sinput_lib_types.h -exec dirname {} \;)
compile() {
  clang -std=gnu11 -g -O1 -fsanitize="$sanitizer" -ffunction-sections -fdata-sections \
    -I "$build" -I rp2040/gcu_1 -I "$lib/include" -I "$lib/include/hal/rp2040" \
    -I "$lib/external/NS-LIB-HID/include" -I "$lib/external/NS2-LIB-HID/include" \
    -I "$lib/external/HHL-TINYUSB-DRIVERS/include" -I "$sinput" "$@"
}
compile -DHOJA_WEBUSB_TEST=1 -Dsettings_config_command_session=fixture_config_command_session -c "${GCU_WEBUSB_SOURCE:-$lib/src/usb/webusb.c}" -o "$build/webusb.o"
compile -c "$lib/src/utilities/settings.c" -o "$build/settings.o"
compile tests/gcu-qualification/webusb.c "$build/webusb.o" "$build/settings.o" -Wl,-dead_strip -o "$build/run"
"$build/run"
compile -DHOJA_WEBUSB_TEST=1 -DHOJA_GCU_R4K_RGB_TELEMETRY=1 \
  -Dsettings_config_command_session=fixture_config_command_session \
  -c "$lib/src/usb/webusb.c" -o "$build/webusb-led.o"
compile -DHOJA_GCU_R4K_RGB_TELEMETRY=1 \
  -c rp2040/gcu_1/rgb_telemetry.c -o "$build/rgb-telemetry.o"
compile -DHOJA_GCU_R4K_RGB_TELEMETRY=1 tests/gcu-qualification/webusb.c \
  "$build/webusb-led.o" "$build/settings.o" "$build/rgb-telemetry.o" \
  -Wl,-dead_strip -o "$build/run-led"
"$build/run-led"
