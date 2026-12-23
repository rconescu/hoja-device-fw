#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
lib=library/HOJA-LIB-RP2040
baseline=${1:-29fa69b89b027744d2ce88b457ef8c23e21e1aab}
git -C "$lib" show "$baseline:src/utilities/tasks.c" > "$build/baseline.c"
for source in "$build/baseline.c" "$lib/src/utilities/tasks.c"; do
  printf '%s\n' "$source"
  clang -O2 -I "$lib/include" tests/gcu-qualification/scheduler-bench.c "$source" -o "$build/bench"
  for window in 1000 2000 4000 8000 10000; do "$build/bench" "$window"; done
done
