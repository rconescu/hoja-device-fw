cmake_minimum_required(VERSION 3.16)
set(PICO_BOARD pico CACHE STRING "RP2040 board")
include(../../rp2040/pico_sdk_import.cmake)
project(gcu_r4k_ram_startup_watchdog C CXX ASM)
pico_sdk_init()

add_executable(gcu-r4k-ram-startup-watchdog main.c)
target_include_directories(gcu-r4k-ram-startup-watchdog PRIVATE
    ../../library/HOJA-LIB-RP2040/include
)
target_compile_definitions(gcu-r4k-ram-startup-watchdog PRIVATE
    PICO_FLASH_SIZE_BYTES=0x100000
    HOJA_BOOT_FLASH_SIZE_BYTES=0x100000
    HOJA_BOOT_RADIO_SIZE=0
    HOJA_BOOT_SIZE=0x8000
    HOJA_BOOT_TOP_SIZE=0x10000
    HOJA_BOOT_STAGE_HEADER_SIZE=0x1000
    PICO_STDIO_USB_ENABLE_RESET_VIA_BAUD_RATE=0
    PICO_STDIO_USB_ENABLE_RESET_VIA_VENDOR_INTERFACE=0
)
target_link_libraries(gcu-r4k-ram-startup-watchdog PRIVATE
    pico_stdlib hardware_flash hardware_watchdog
)
pico_set_binary_type(gcu-r4k-ram-startup-watchdog no_flash)
pico_enable_stdio_usb(gcu-r4k-ram-startup-watchdog 0)
pico_enable_stdio_uart(gcu-r4k-ram-startup-watchdog 0)
pico_add_extra_outputs(gcu-r4k-ram-startup-watchdog)
