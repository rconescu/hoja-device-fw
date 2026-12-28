#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
clang -std=c11 -Wall -Wextra -Werror -O1 -g -pthread -fsanitize=thread \
    "$root/tests/gcu-qualification/grip-trace-stress.c" -o "$build/grip-trace-stress"
"$build/grip-trace-stress"
