cmake_minimum_required(VERSION 3.16)
set(PICO_BOARD pico CACHE STRING "RP2040 board")
include(../../rp2040/pico_sdk_import.cmake)
project(gcu_r4k_radio_recovery C CXX ASM)
pico_sdk_init()

add_executable(gcu-r4k-radio-recovery main.c)
target_include_directories(gcu-r4k-radio-recovery PRIVATE
    ../../rp2040/gcu_1 ../../library/HOJA-LIB-RP2040/include
)
target_link_libraries(gcu-r4k-radio-recovery PRIVATE pico_stdlib)
pico_set_binary_type(gcu-r4k-radio-recovery no_flash)
pico_enable_stdio_uart(gcu-r4k-radio-recovery 0)
pico_enable_stdio_usb(gcu-r4k-radio-recovery 0)
pico_add_extra_outputs(gcu-r4k-radio-recovery)
