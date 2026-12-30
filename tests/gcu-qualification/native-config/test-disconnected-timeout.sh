#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
clang -std=c11 -g -O1 -fsanitize=address,undefined \
  -DGCU_IDLE_MANAGER_HOST_TEST=1 -DHOJA_GCU_R4K_DISCONNECT_TIMEOUT=1 \
  -DHOJA_GCU_R4K_IDLE_POLICY=1 \
  -I tests/gcu-qualification/native-config -I library/HOJA-LIB-RP2040/include \
  library/HOJA-LIB-RP2040/src/input/idle_manager.c \
  tests/gcu-qualification/native-config/test-disconnected-timeout.c \
  -o "$tmp/disconnected-timeout"
"$tmp/disconnected-timeout"
printf 'Disconnected battery timeout production-task cases passed\n'
