#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
floss="${GCU_FLOSS_TEST_SOURCE:-$root/library/HOJA-LIB-RP2040/external/floss}"
build="${GCU_FLOSS_TEST_BUILD:-$root/.git/qualification/floss-host-sweep}"
bond_test_flag=""
if [ -n "${GCU_FLOSS_TEST_SOURCE:-}" ] && [ "${GCU_FLOSS_GRIP_CHANNEL_TRACE:-0}" != 1 ]; then
  bond_test_flag="-DGCU_FLOSS_BOND_TEST=1"
fi
if [ "${GCU_FLOSS_GRIP_CHANNEL_TRACE:-0}" = 1 ]; then
  bond_test_flag="$bond_test_flag -DGCU_FLOSS_GRIP_CHANNEL_TRACE=1"
fi
cmake -S "$floss" -B "$build" -DFLOSS_BUILD_TESTS=ON -DCMAKE_BUILD_TYPE=Debug
cmake --build "$build" --target floss floss_sim floss_h4 --parallel 4
cc -std=c11 -Wall -Wextra -Werror $bond_test_flag -I"$floss/tests" -I"$floss/include" \
    -I"$floss/src" -I"$floss/transport/sim" \
    -I"$root/library/HOJA-LIB-RP2040/include" \
    "$root/tests/gcu-qualification/floss-host-sweep.c" \
    "$root/library/HOJA-LIB-RP2040/src/utilities/console_hosts.c" \
    "$floss/tests/floss_test.c" "$floss/tests/test_hal.c" "$floss/tests/test_common.c" \
    "$build/libfloss_sim.a" "$build/libfloss_h4.a" "$build/libfloss.a" \
    -o "$build/gcu-host-sweep"
FLOSS_TEST_QUIET=1 "$build/gcu-host-sweep"
