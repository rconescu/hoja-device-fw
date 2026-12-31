#!/bin/sh
set -eu
output=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
cd "$(dirname "$0")/../.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
lib=library/HOJA-LIB-RP2040
extra_flags=
extra_sources=
sanitizer=${GCU_VIRTUAL_SANITIZER:-address,undefined}
case "$sanitizer" in
  address,undefined|thread|none) ;;
  *) echo 'Unsupported virtual-controller sanitizer' >&2; exit 2 ;;
esac
compile_mode='-g -O1'
sanitize_flags="-fsanitize=$sanitizer"
if [ "$sanitizer" = none ]; then
  # Timing runs use optimized production logic without sanitizer overhead.
  compile_mode='-O3'
  sanitize_flags=
fi
if [ "${GCU_VIRTUAL_MAPPER_BENCH:-0}" = 1 ]; then
  if [ "${GCU_VIRTUAL_MAPPER:-0}" != 1 ]; then
    echo 'Mapped-input benchmark requires production mapper' >&2; exit 2
  fi
  extra_flags="$extra_flags -DGCU_VIRTUAL_MAPPER_BENCH=1"
fi
if [ "${GCU_VIRTUAL_TURBO:-0}" = 1 ]; then
  extra_flags="$extra_flags -DHOJA_GCU_R4K_TURBO=1"
  extra_sources="$lib/src/input/turbo.c $lib/src/input/turbo_runtime.c $lib/src/input/turbo_config.c"
fi
if [ "${GCU_VIRTUAL_FACE_SEQUENCE:-0}" = 1 ]; then
  extra_flags="$extra_flags -DHOJA_GCU_R4K_FACE_SEQUENCE=1"
  # The V4 runtime accepts the read-only legacy prefix of a later V5 record,
  # even when V5 editing is disabled. Match the production source list.
  extra_sources="$extra_sources $lib/src/input/face_sequence.c $lib/src/input/face_sequence_v5.c $lib/src/input/face_sequence_runtime.c $lib/src/input/face_sequence_config.c"
fi
if [ "${GCU_VIRTUAL_RGB:-0}" = 1 ]; then
  extra_flags="$extra_flags -DHOJA_GCU_R4K_RGB_RULES=1"
  extra_sources="$extra_sources $lib/src/devices/animations/rgb_rules.c $lib/src/devices/animations/rgb_rules_config.c"
fi
if [ "${GCU_VIRTUAL_HOST_PROFILE:-0}" = 1 ]; then
  extra_flags="$extra_flags -DHOJA_GCU_R4K_HOST_PROFILE=1"
fi
if [ "${GCU_VIRTUAL_PROFILE_SNAPSHOT:-0}" = 1 ]; then
  extra_flags="$extra_flags -DHOJA_GCU_R4K_PROFILE_SNAPSHOT=1"
fi
if [ "${GCU_VIRTUAL_PROFILE_RESTORE:-0}" = 1 ]; then
  if [ "${GCU_VIRTUAL_PROFILE_SNAPSHOT:-0}" != 1 ]; then
    echo 'Profile restore virtual build requires snapshot support' >&2; exit 2
  fi
  extra_flags="$extra_flags -DHOJA_GCU_R4K_PROFILE_RESTORE=1"
fi
if [ "${GCU_VIRTUAL_STARTUP_PROFILES:-0}" = 1 ]; then
  extra_flags="$extra_flags -DHOJA_GCU_R4K_STARTUP_PROFILES=1"
  extra_sources="$extra_sources $lib/src/utilities/startup_profiles.c"
fi
if [ "${GCU_VIRTUAL_MAPPER:-0}" = 1 ]; then
  extra_flags="$extra_flags -DGCU_VIRTUAL_MAPPER=1"
  extra_sources="$extra_sources $lib/src/input/mapper.c"
fi
if [ "${GCU_VIRTUAL_PROGRAMMING:-0}" = 1 ]; then
  if [ "${GCU_VIRTUAL_MAPPER:-0}" != 1 ]; then
    echo 'Programming virtual build requires production mapper' >&2; exit 2
  fi
  extra_flags="$extra_flags -DHOJA_GCU_R4K_PROGRAMMING_MODE=1"
  extra_sources="$extra_sources $lib/src/input/programming_chord.c $lib/src/input/programming_mode.c"
  if [ "${GCU_VIRTUAL_TURBO:-0}" = 1 ]; then
    extra_sources="$extra_sources $lib/src/input/programming_turbo_edit.c"
  fi
  if [ "${GCU_VIRTUAL_FACE_SEQUENCE:-0}" = 1 ]; then
    extra_sources="$extra_sources $lib/src/input/programming_recorder.c"
  fi
fi
if [ "${GCU_VIRTUAL_DISCONNECT_TIMEOUT:-0}" = 1 ]; then
  extra_flags="$extra_flags -DGCU_VIRTUAL_DISCONNECT_TIMEOUT=1 -DHOJA_GCU_R4K_DISCONNECT_TIMEOUT=1"
fi
mkdir -p "$build/pico" "$build/hardware/structs"
printf "%s\n" "typedef volatile unsigned io_rw_32; extern struct { io_rw_32 scratch[8]; } *watchdog_hw;" > "$build/hardware/structs/watchdog.h"
cat > "$build/pico/multicore.h" <<'STUB'
#define auto_init_mutex(name) static int name
#define mutex_enter_blocking(mutex) ((void)(mutex))
#define mutex_exit(mutex) ((void)(mutex))
STUB
cat > "$build/hardware/flash.h" <<'STUB'
#include <stdint.h>
#define FLASH_SECTOR_SIZE 4096u
#define FLASH_PAGE_SIZE 256u
#define PICO_FLASH_SIZE_BYTES 1048576u
extern uint8_t virtual_flash[PICO_FLASH_SIZE_BYTES];
#define XIP_BASE ((uintptr_t)virtual_flash)
STUB
clang -std=gnu11 $compile_mode $sanitize_flags -ffunction-sections -fdata-sections \
  -DHOJA_BOOTLOADER=1 -DHOJA_BOOT_FLASH_SIZE_BYTES=1048576 -DHOJA_BOOT_RADIO_SIZE=0 \
  -DHOJA_GCU_R4K_RECORD_SCHEMA=1 \
  -DHOJA_BOOT_SIZE=0x8000 -DHOJA_BOOT_TOP_SIZE=0x10000 -DHOJA_BOOT_STAGE_HEADER_SIZE=0x1000 \
  -DHOJA_GCU_R4K_HOST_CAPTURE=1 -DHOJA_GCU_R4K_HOST_CONFIG=1 \
  -DHOJA_GCU_R4K_HOST_CONTROL=1 \
  $extra_flags \
  -I "$build" -I rp2040/gcu_1 -I "$lib/include" -I "$lib/include/hal/rp2040" \
  -I "$lib/external/NS-LIB-HID/include" -I "$lib/external/NS2-LIB-HID/include" \
  -I "$lib/external/SINPUT-LIB-HID/include" -I "$lib/external/HHL-TINYUSB-DRIVERS/include" \
  tests/gcu-qualification/virtual.c \
  "$lib/src/usb/webusb.c" "$lib/src/utilities/settings.c" "$lib/src/utilities/profiles.c" \
  "$lib/src/utilities/console_hosts.c" \
  "$lib/src/input/motion_gesture.c" "$lib/external/NS-LIB-HID/ns_lib_motion.c" \
  "$lib/src/input/analog.c" "$lib/src/input/imu.c" "$lib/src/utilities/interval.c" \
  "$lib/src/input/stick_scaling.c" "$lib/src/input/stick_deadzone.c" \
  "$lib/src/input/idle_manager.c" "$lib/src/input/snapback.c" "$lib"/src/input/snapback/*.c \
  "$lib/src/input/hover.c" "$lib/src/hal/rp2040/record_hal.c" \
  $extra_sources -Wl,-dead_strip -o "$output"
