#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang -std=gnu11 -Wall -Wextra -Werror -g -O1 -fsanitize=address,undefined \
  -I rp2040/gcu_1 -I library/HOJA-LIB-RP2040/include \
  rp2040/gcu_1/rgb_telemetry.c tests/gcu-qualification/rgb-telemetry.c \
  -o "$work/rgb-telemetry"
"$work/rgb-telemetry"
