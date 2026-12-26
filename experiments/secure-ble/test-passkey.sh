#!/bin/sh
set -eu
cd "$(dirname "$0")"
out=$(mktemp "${TMPDIR:-/tmp}/gcu-passkey.XXXXXX")
trap 'rm -f "$out"' EXIT
clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
  passkey_input.c test-passkey.c -o "$out"
"$out"
printf '%s\n' 'Experimental secure-BLE passkey input boundaries passed.'
