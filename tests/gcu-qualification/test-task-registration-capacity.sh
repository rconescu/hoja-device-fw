#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
lib="$root/library/HOJA-LIB-RP2040"
build=$(mktemp -d)
trap 'rm -r "$build"' EXIT
git -C "$lib" show 041e9a9c397471b9b46ffe93503f465207ca151a:src/utilities/tasks.c > "$build/before.c"
for version in before current; do
    if [ "$version" = before ]; then
        source="$build/before.c"
        expected=0
    else
        source="$lib/src/utilities/tasks.c"
        expected=1
    fi
    clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined \
        -I "$lib/include" "$root/tests/gcu-qualification/task-registration-capacity.c" \
        "$source" -o "$build/$version"
    "$build/$version" "$expected"
done
