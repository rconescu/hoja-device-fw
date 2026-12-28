#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
lib="$root/library/HOJA-LIB-RP2040"
base=a274af976b473f90fd9ad7078401449a373cd7e2
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
git -C "$lib" show "$base:src/utilities/tasks.c" > "$build/old.c"
for version in old current; do
    if [ "$version" = old ]; then
        source="$build/old.c"
        expected=0
    else
        source="$lib/src/utilities/tasks.c"
        expected=1
    fi
    clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
        -I "$lib/include" "$root/tests/gcu-qualification/task-signal-claim.c" \
        "$source" -o "$build/$version"
    "$build/$version" "$expected"
done
