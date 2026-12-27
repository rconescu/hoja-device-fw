#!/bin/sh
set -eu
cd "$(dirname "$0")"
src=../../library/HOJA-LIB-RP2040/src/hal/rp2040/secure_ble
out=$(mktemp "${TMPDIR:-/tmp}/gcu-passkey.XXXXXX")
trap 'rm -f "$out"' EXIT
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I"$src" "$src/passkey_input.c" test-passkey.c -o "$out"
"$out"
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I"$src" "$src/secure_session.c" test-secure-session.c -o "$out"
"$out"
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I"$src" "$src/secure_session.c" "$src/secure_channel.c" test-secure-channel.c -o "$out"
"$out"
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -DGCU_SECURE_BLE_HOST_TEST=1 -I"$src" \
  -I../../library/HOJA-LIB-RP2040/external/floss/include \
  "$src/hci_nonce.c" "$src/secure_session.c" "$src/secure_channel.c" test-hci-nonce.c -o "$out"
"$out"
printf '%s\n' 'Experimental secure-BLE passkey, session, command and HCI nonce boundaries passed.'
