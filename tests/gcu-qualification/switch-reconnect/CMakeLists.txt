cmake_minimum_required(VERSION 3.16)
project(gcu_switch_reconnect_tests C)
enable_testing()

get_filename_component(hoja "${CMAKE_CURRENT_SOURCE_DIR}/../../../library/HOJA-LIB-RP2040" ABSOLUTE)
set(floss_source "${hoja}/external/floss")
set(FLOSS_BUILD_POSIX OFF CACHE BOOL "" FORCE)
set(FLOSS_BUILD_TESTS ON CACHE BOOL "" FORCE)
add_subdirectory("${floss_source}" floss)

add_executable(gcu_hid_resume hid-resume.c
    "${floss_source}/tests/floss_test.c"
    "${floss_source}/tests/test_hal.c"
    "${floss_source}/tests/test_common.c")
target_include_directories(gcu_hid_resume PRIVATE "${floss_source}/tests" "${floss_source}/src" "${hoja}/include")
target_link_libraries(gcu_hid_resume PRIVATE floss_sim floss_h4 floss)
set_target_properties(gcu_hid_resume PROPERTIES C_STANDARD 11 C_STANDARD_REQUIRED ON C_EXTENSIONS OFF)
add_test(NAME gcu_hid_resume COMMAND gcu_hid_resume)
