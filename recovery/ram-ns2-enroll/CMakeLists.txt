cmake_minimum_required(VERSION 3.16)
set(PICO_BOARD pico CACHE STRING "RP2040 board")
include(../../rp2040/pico_sdk_import.cmake)
project(gcu_r4k_ram_ns2_enroll C CXX ASM)
pico_sdk_init()
option(GCU_NS2_DEBUG_ROM "Return to ROM with an SRAM stage marker if the USB diagnostic cannot start" OFF)

set(HHL_TUSB_DRIVER_XINPUT_ENABLE OFF CACHE BOOL "" FORCE)
set(HHL_TUSB_DRIVER_SLIPPI_ENABLE OFF CACHE BOOL "" FORCE)
add_subdirectory(../../library/HOJA-LIB-RP2040/external/HHL-TINYUSB-DRIVERS hhl_tusb)
add_subdirectory(../../library/HOJA-LIB-RP2040/external/NS2-LIB-HID ns2_hid)

add_executable(gcu-r4k-ram-ns2-enroll main.c identity.c)
target_include_directories(gcu-r4k-ram-ns2-enroll PRIVATE
    ../../rp2040/gcu_1
    ../../library/HOJA-LIB-RP2040/include
    ../../library/HOJA-LIB-RP2040/include/hal/rp2040
)
target_compile_definitions(gcu-r4k-ram-ns2-enroll PRIVATE
    PICO_FLASH_SIZE_BYTES=0x100000
    PICO_STDIO_USB_ENABLE_RESET_VIA_BAUD_RATE=0
    PICO_STDIO_USB_ENABLE_RESET_VIA_VENDOR_INTERFACE=0
    GCU_NS2_DEBUG_ROM=$<BOOL:${GCU_NS2_DEBUG_ROM}>
)
target_link_libraries(gcu-r4k-ram-ns2-enroll PRIVATE
    pico_stdlib hardware_flash hardware_watchdog hhl_tinyusb_drivers ns2_lib_hid
)
pico_set_binary_type(gcu-r4k-ram-ns2-enroll no_flash)
pico_enable_stdio_usb(gcu-r4k-ram-ns2-enroll 0)
pico_enable_stdio_uart(gcu-r4k-ram-ns2-enroll 0)
pico_add_extra_outputs(gcu-r4k-ram-ns2-enroll)

if(GCU_NS2_DEBUG_ROM)
    add_executable(gcu-r4k-ram-ns2-marker marker.c)
    target_compile_definitions(gcu-r4k-ram-ns2-marker PRIVATE
        PICO_STDIO_USB_ENABLE_RESET_VIA_BAUD_RATE=0
        PICO_STDIO_USB_ENABLE_RESET_VIA_VENDOR_INTERFACE=0
    )
    target_link_libraries(gcu-r4k-ram-ns2-marker PRIVATE pico_stdlib hardware_watchdog)
    pico_set_binary_type(gcu-r4k-ram-ns2-marker no_flash)
    pico_enable_stdio_uart(gcu-r4k-ram-ns2-marker 0)
    pico_enable_stdio_usb(gcu-r4k-ram-ns2-marker 1)
    pico_add_extra_outputs(gcu-r4k-ram-ns2-marker)
endif()
