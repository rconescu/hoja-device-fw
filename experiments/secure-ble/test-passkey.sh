#!/bin/sh
set -eu
cd "$(dirname "$0")"
out=$(mktemp "${TMPDIR:-/tmp}/gcu-passkey.XXXXXX")
trap 'rm -f "$out"' EXIT
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  passkey_input.c test-passkey.c -o "$out"
"$out"
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  secure_session.c test-secure-session.c -o "$out"
"$out"
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  secure_session.c secure_channel.c test-secure-channel.c -o "$out"
"$out"
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I../../library/HOJA-LIB-RP2040/external/floss/include \
  hci_nonce.c test-hci-nonce.c -o "$out"
"$out"
printf '%s\n' 'Experimental secure-BLE passkey, session, command and HCI nonce boundaries passed.'
