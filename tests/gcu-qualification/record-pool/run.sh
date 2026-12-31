#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
lib=library/HOJA-LIB-RP2040
bin=$(mktemp)
trap 'rm -f "$bin"' EXIT
clang -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined -g \
    -DHOJA_BOOTLOADER=1 -DHOJA_BOOT_FLASH_SIZE_BYTES=1048576 \
    -DHOJA_BOOT_RADIO_SIZE=0 -DHOJA_BOOT_SIZE=0x8000 \
    -DHOJA_BOOT_TOP_SIZE=0x10000 -DHOJA_BOOT_STAGE_HEADER_SIZE=0x1000 \
    -DHOJA_GCU_R4K_RECORD_SCHEMA="${GCU_RECORD_SCHEMA:-1}" \
    -I tests/gcu-qualification/record-pool/stubs \
    -I tests/gcu-qualification/ble-config/stubs \
    -I rp2040/gcu_1 -I "$lib/include" \
    tests/gcu-qualification/record-pool/record_pool_test.c \
    "$lib/src/input/face_sequence_v5.c" \
    "$lib/src/input/face_sequence.c" \
    "$lib/src/hal/rp2040/record_hal.c" \
    "$lib/src/utilities/console_hosts.c" -o "$bin"
"$bin"
clang -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined -g \
    -DHOJA_BOOTLOADER=1 -DHOJA_BOOT_FLASH_SIZE_BYTES=1048576 \
    -DHOJA_BOOT_RADIO_SIZE=0 -DHOJA_BOOT_SIZE=0x8000 \
    -DHOJA_BOOT_TOP_SIZE=0x10000 -DHOJA_BOOT_STAGE_HEADER_SIZE=0x1000 \
    -DHOJA_GCU_R4K_RECORD_SCHEMA=0 \
    -I tests/gcu-qualification/record-pool/stubs \
    -I tests/gcu-qualification/ble-config/stubs \
    -I rp2040/gcu_1 -I "$lib/include" \
    tests/gcu-qualification/record-pool/legacy_rollback_test.c \
    "$lib/src/hal/rp2040/record_hal.c" -o "$bin"
"$bin"
