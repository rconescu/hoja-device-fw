cmake_minimum_required(VERSION 3.16)
project(gcu_switch_battery_tests C)

enable_testing()

set(hoja "${CMAKE_CURRENT_LIST_DIR}/../../library/HOJA-LIB-RP2040")
add_subdirectory("${hoja}/external/NS-LIB-HID" ns)
add_subdirectory("${hoja}/external/NS2-LIB-HID" ns2)

add_executable(gcu_switch_battery_test battery_test.c "${hoja}/src/cores/switch_battery.c")
target_compile_features(gcu_switch_battery_test PRIVATE c_std_11)
target_compile_definitions(gcu_switch_battery_test PRIVATE HOJA_NS2=1)
target_include_directories(gcu_switch_battery_test PRIVATE
    "../../rp2040/gcu_1"
    "${hoja}/include"
)
target_link_libraries(gcu_switch_battery_test PRIVATE ns_lib_hid ns2_lib_hid)
add_test(NAME gcu_switch_battery COMMAND gcu_switch_battery_test)
