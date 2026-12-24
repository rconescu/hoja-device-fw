cmake_minimum_required(VERSION 3.13)
project(gcu_floss_suspend C)

set(FLOSS_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(FLOSS_BUILD_POSIX OFF CACHE BOOL "" FORCE)
set(FLOSS_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../../../library/HOJA-LIB-RP2040/external/floss")
add_subdirectory("${FLOSS_ROOT}" floss)

add_executable(gcu_floss_suspend
    suspend.c
    "${FLOSS_ROOT}/tests/floss_test.c"
    "${FLOSS_ROOT}/tests/test_hal.c"
    "${FLOSS_ROOT}/tests/test_common.c")
target_include_directories(gcu_floss_suspend PRIVATE "${FLOSS_ROOT}/tests" "${FLOSS_ROOT}/src")
target_link_libraries(gcu_floss_suspend PRIVATE floss_sim floss_h4 floss)
set_target_properties(gcu_floss_suspend PROPERTIES C_STANDARD 11 C_STANDARD_REQUIRED ON C_EXTENSIONS OFF)
