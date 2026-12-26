#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
lib=library/HOJA-LIB-RP2040
clang -O2 -std=c11 -ffunction-sections -fdata-sections -Wl,-dead_strip \
  -I "$lib/include" tests/gcu-qualification/rgb-rules/bench_snapshot.c \
  "$lib/src/devices/animations/rgb_rules.c" -o "$build/bench"
"$build/bench"
