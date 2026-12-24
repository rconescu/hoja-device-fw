cmake_minimum_required(VERSION 3.16)
set(PICO_BOARD pico CACHE STRING "RP2040 board")
include(../../rp2040/pico_sdk_import.cmake)
project(gcu_r4k_standby C CXX ASM)
pico_sdk_init()

option(GCU_STANDBY_USB_TRACE "Keep USB reporting active during the SRAM HOME check" OFF)
option(GCU_STANDBY_RADIO_TEST "Restart the radio after the standby timeout for diagnostic tracing" OFF)
if(GCU_STANDBY_RADIO_TEST AND NOT GCU_STANDBY_USB_TRACE)
    message(FATAL_ERROR "GCU_STANDBY_RADIO_TEST requires GCU_STANDBY_USB_TRACE")
endif()

add_executable(gcu-r4k-standby main.c)
target_include_directories(gcu-r4k-standby PRIVATE
    ../../rp2040/gcu_1 ../../library/HOJA-LIB-RP2040/include
)
target_link_libraries(gcu-r4k-standby PRIVATE pico_stdlib hardware_i2c hardware_watchdog)
target_compile_definitions(gcu-r4k-standby PRIVATE
    PICO_STDIO_USB_ENABLE_RESET_VIA_BAUD_RATE=0
    PICO_STDIO_USB_ENABLE_RESET_VIA_VENDOR_INTERFACE=0
    GCU_STANDBY_USB_TRACE=$<BOOL:${GCU_STANDBY_USB_TRACE}>
    GCU_STANDBY_RADIO_TEST=$<BOOL:${GCU_STANDBY_RADIO_TEST}>
)
pico_set_binary_type(gcu-r4k-standby no_flash)
pico_enable_stdio_uart(gcu-r4k-standby 0)
pico_enable_stdio_usb(gcu-r4k-standby 1)
pico_add_extra_outputs(gcu-r4k-standby)
