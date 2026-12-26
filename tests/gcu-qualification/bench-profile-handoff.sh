#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
lib=library/HOJA-LIB-RP2040
clang -std=c11 -O2 -fsanitize=address,undefined -fno-omit-frame-pointer \
  -I "$lib/include" tests/gcu-qualification/profile-handoff-scheduler.c \
  "$lib/src/utilities/tasks.c" -o "$build/bench"
"$build/bench"
