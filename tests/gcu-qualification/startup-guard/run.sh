#!/bin/sh
set -eu
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
temporary=$(mktemp -d)
trap 'rm -rf "$temporary"' EXIT HUP INT TERM
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I "$root/tests/gcu-qualification/startup-guard/stubs" \
  -I "$root/library/HOJA-LIB-RP2040/include" \
  "$root/tests/gcu-qualification/startup-guard/startup_guard_test.c" \
  -o "$temporary/startup-guard-test"
"$temporary/startup-guard-test"
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  -I "$root/tests/gcu-qualification/startup-guard/stubs" \
  -I "$root/library/HOJA-LIB-RP2040/include" \
  "$root/tests/gcu-qualification/startup-guard/ram_watchdog_test.c" \
  -o "$temporary/ram-watchdog-test"
"$temporary/ram-watchdog-test"
