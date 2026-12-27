#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
floss=${FLOSS_SOURCE_OVERRIDE:-"$here/../../library/HOJA-LIB-RP2040/external/floss"}
core="$here/../../library/HOJA-LIB-RP2040/src/hal/rp2040/secure_ble"
temp=$(mktemp -d "${TMPDIR:-/tmp}/gcu-hci-nonce.XXXXXX")
trap 'rm -rf "$temp"' EXIT
cat > "$temp/CMakeLists.txt" <<'EOF'
cmake_minimum_required(VERSION 3.13)
project(gcu_nonce_sim C)
set(FLOSS_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(FLOSS_BUILD_POSIX OFF CACHE BOOL "" FORCE)
add_subdirectory("${FLOSS_SOURCE}" floss-build)
add_executable(gcu_nonce_sim
  "${GCU_SOURCE}/test-hci-nonce-sim.c"
  "${GCU_CORE}/hci_nonce.c"
  "${FLOSS_SOURCE}/tests/test_common.c"
  "${FLOSS_SOURCE}/tests/test_hal.c"
  "${FLOSS_SOURCE}/tests/floss_test.c")
target_include_directories(gcu_nonce_sim PRIVATE
  "${GCU_CORE}" "${FLOSS_SOURCE}/tests" "${FLOSS_SOURCE}/src"
  "${FLOSS_SOURCE}/transport/sim")
target_compile_definitions(gcu_nonce_sim PRIVATE GCU_SECURE_BLE_HOST_TEST=1)
if(GCU_SMP_GETTER_TEST)
  target_compile_definitions(gcu_nonce_sim PRIVATE GCU_SMP_GETTER_TEST=1)
endif()
target_link_libraries(gcu_nonce_sim PRIVATE floss_sim floss_h4 floss)
set_target_properties(gcu_nonce_sim PROPERTIES C_STANDARD 11 C_STANDARD_REQUIRED ON)
EOF
cmake -S "$temp" -B "$temp/build" -DFLOSS_SOURCE="$floss" \
  -DGCU_SOURCE="$here" -DGCU_CORE="$core" \
  -DGCU_SMP_GETTER_TEST="${GCU_SMP_GETTER_TEST:-0}" >/dev/null
cmake --build "$temp/build" --target gcu_nonce_sim -j 4 >/dev/null
FLOSS_TEST_QUIET=1 "$temp/build/gcu_nonce_sim"
