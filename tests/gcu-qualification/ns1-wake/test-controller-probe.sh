#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)
source_dir="$root/tests/gcu-qualification/ns1-wake"
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT HUP INT TERM
${CC:-clang} -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
    -fno-omit-frame-pointer -DGCU_NS1_PROBE_HOST_TEST \
    -I "$source_dir/probe_host_stubs" -I "$source_dir" \
    "$source_dir/esp32_controller_probe.c" \
    "$source_dir/controller_probe_host_test.c" \
    -o "$build_dir/controller-probe-test"
"$build_dir/controller-probe-test"
