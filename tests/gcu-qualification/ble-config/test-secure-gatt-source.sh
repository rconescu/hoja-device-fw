#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
out=$(mktemp "${TMPDIR:-/tmp}/gcu-secure-gatt.XXXXXX")
trap 'rm -f "$out"' EXIT
lib=library/HOJA-LIB-RP2040
case "$(uname -s)" in
  Darwin) gc_flag=-Wl,-dead_strip ;;
  Linux) gc_flag=-Wl,--gc-sections ;;
  *) exit 2 ;;
esac
clang -std=gnu11 -O1 -g -Wall -Wextra -fsanitize=address,undefined \
  -ffunction-sections -fdata-sections -DHOJA_BT_FLOSS=1 \
  -DHOJA_GCU_R4K_SECURE_BLE_CONFIG=1 \
  -DHOJA_GCU_R4K_RGB_RULES=1 \
  -DHOJA_GCU_R4K_HOST_CONFIG=1 \
  -DHOJA_GCU_R4K_HOST_CONTROL=1 \
  -DHOJA_GCU_R4K_TURBO=1 -DHOJA_GCU_R4K_FACE_SEQUENCE=1 \
  -DHOJA_GCU_R4K_PROFILE_SNAPSHOT=1 -DHOJA_GCU_R4K_PROFILE_RESTORE=1 \
  -DHOJA_GCU_R4K_STARTUP_PROFILES=1 \
  -I tests/gcu-qualification/ble-config/stubs -I rp2040/gcu_1 \
  -I "$lib/include" -I "$lib/include/hal/rp2040" \
  -I "$lib/external/floss/include" \
  -I "$lib/external/NS-LIB-HID/include" \
  -I "$lib/external/NS2-LIB-HID/include" \
  -I "$lib/external/SINPUT-LIB-HID/include" \
  "$lib/src/hal/rp2040/secure_ble/secure_channel.c" \
  "$lib/src/hal/rp2040/secure_ble/secure_session.c" \
  "$lib/src/hal/rp2040/secure_ble/hci_nonce.c" \
  "$lib/src/hal/rp2040/secure_ble/passkey_input.c" \
  tests/gcu-qualification/ble-config/secure_gatt_source_test.c \
  "$gc_flag" -o "$out"
"$out"
printf '%s\n' 'Production secure GATT callback boundary passed under ASan/UBSan.'
