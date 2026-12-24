cmake_minimum_required(VERSION 3.16)
set(PICO_BOARD pico CACHE STRING "RP2040 board")
include(../../rp2040/pico_sdk_import.cmake)
project(gcu_r4k_ram_ns2_wake C CXX ASM)
pico_sdk_init()

add_subdirectory(../../library/HOJA-LIB-RP2040/external/NS2-LIB-HID ns2_hid)
add_executable(gcu-r4k-ram-ns2-wake main.c ../ram-ns2-enroll/identity.c
    ../ram-standby/radio_probe.c ../../library/HOJA-LIB-RP2040/src/drivers/bluetooth/hlink.c)
target_include_directories(gcu-r4k-ram-ns2-wake PRIVATE
    ../ram-ns2-enroll ../ram-standby ../../rp2040/gcu_1
    ../../library/HOJA-LIB-RP2040/include
)
target_compile_definitions(gcu-r4k-ram-ns2-wake PRIVATE
    PICO_FLASH_SIZE_BYTES=0x100000
    PICO_STDIO_USB_ENABLE_RESET_VIA_BAUD_RATE=0
    PICO_STDIO_USB_ENABLE_RESET_VIA_VENDOR_INTERFACE=0
    GCU_NS2_WAKE=1
    GCU_STANDBY_HCI_LONG_INQUIRY=0
)
target_link_libraries(gcu-r4k-ram-ns2-wake PRIVATE pico_stdlib hardware_flash hardware_i2c
    hardware_watchdog pico_rand ns2_lib_hid)
pico_set_binary_type(gcu-r4k-ram-ns2-wake no_flash)
pico_enable_stdio_usb(gcu-r4k-ram-ns2-wake 1)
pico_enable_stdio_uart(gcu-r4k-ram-ns2-wake 0)
pico_add_extra_outputs(gcu-r4k-ram-ns2-wake)
