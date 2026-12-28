#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
clang -std=c11 -Wall -Wextra -Werror -O1 -g -pthread -fsanitize=address,undefined \
    "$root/tests/gcu-qualification/grip-trace.c" -o "$build/grip-trace"
"$build/grip-trace"
clang -std=c11 -Wall -Wextra -Werror -O1 -g -pthread -fsanitize=address,undefined \
    "$root/tests/gcu-qualification/grip-visual.c" -o "$build/grip-visual"
"$build/grip-visual"
