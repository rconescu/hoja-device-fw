cmake_minimum_required(VERSION 3.16)
set(PICO_BOARD pico CACHE STRING "RP2040 board")
include(../../rp2040/pico_sdk_import.cmake)
project(gcu_r4k_standby C CXX ASM)
pico_sdk_init()

option(GCU_STANDBY_USB_TRACE "Keep USB reporting active during the SRAM HOME check" OFF)
option(GCU_STANDBY_USB_LOW_CLOCK "Run the USB trace using the USB PLL alone" OFF)
option(GCU_STANDBY_GPIO_WAKE "Use GPIO edges to wake before the next charger status check" OFF)
option(GCU_STANDBY_RADIO_TEST "Restart the radio after the standby timeout for diagnostic tracing" OFF)
option(GCU_STANDBY_HCI_PROBE "Measure stock ESP32 HCI commands and bridge-only battery readings" OFF)
option(GCU_STANDBY_BATTERY_CYCLE "Measure repeated bridge-only battery sampling across radio resets" OFF)
option(GCU_STANDBY_BATTERY_TRIAL "Exercise bounded standby with fresh battery telemetry" OFF)
option(GCU_STANDBY_HCI_PERIPHERAL "Run the unauthenticated BLE peripheral interval diagnostic" OFF)
option(GCU_STANDBY_HCI_COEXISTENCE "Test simultaneous Classic and BLE links" OFF)
option(GCU_STANDBY_HCI_LONG_INQUIRY "Run long Classic discovery before the simultaneous-link test" OFF)
option(GCU_STANDBY_HCI_POST_BLE "Test a fresh Classic connection after BLE disconnects" OFF)
option(GCU_STANDBY_HCI_CLASSIC_FEATURES "Read Classic HCI feature and command reports without RF traffic" OFF)
if((GCU_STANDBY_RADIO_TEST OR GCU_STANDBY_USB_LOW_CLOCK) AND NOT GCU_STANDBY_USB_TRACE)
    message(FATAL_ERROR "Radio testing and USB low-clock mode require GCU_STANDBY_USB_TRACE")
endif()
if(GCU_STANDBY_HCI_PROBE AND NOT GCU_STANDBY_RADIO_TEST)
    message(FATAL_ERROR "GCU_STANDBY_HCI_PROBE requires GCU_STANDBY_RADIO_TEST")
endif()
if(GCU_STANDBY_BATTERY_CYCLE AND (NOT GCU_STANDBY_HCI_PROBE OR NOT GCU_STANDBY_USB_LOW_CLOCK))
    message(FATAL_ERROR "GCU_STANDBY_BATTERY_CYCLE requires the HCI probe and USB low-clock mode")
endif()
if(GCU_STANDBY_HCI_PERIPHERAL AND (NOT GCU_STANDBY_HCI_PROBE OR GCU_STANDBY_BATTERY_CYCLE))
    message(FATAL_ERROR "Peripheral testing requires the HCI probe without battery cycling")
endif()
if((GCU_STANDBY_HCI_COEXISTENCE OR GCU_STANDBY_HCI_POST_BLE) AND NOT GCU_STANDBY_HCI_PERIPHERAL)
    message(FATAL_ERROR "Classic handoff testing requires the BLE peripheral probe")
endif()
if(GCU_STANDBY_HCI_COEXISTENCE AND GCU_STANDBY_HCI_POST_BLE)
    message(FATAL_ERROR "Select either live coexistence or a Classic connection after BLE")
endif()
if(GCU_STANDBY_HCI_LONG_INQUIRY AND NOT GCU_STANDBY_HCI_COEXISTENCE)
    message(FATAL_ERROR "Long inquiry testing requires the coexistence probe")
endif()
if(GCU_STANDBY_HCI_CLASSIC_FEATURES AND (NOT GCU_STANDBY_HCI_PROBE OR GCU_STANDBY_BATTERY_CYCLE OR
        GCU_STANDBY_HCI_PERIPHERAL OR GCU_STANDBY_HCI_COEXISTENCE OR GCU_STANDBY_HCI_POST_BLE))
    message(FATAL_ERROR "Classic feature reads require an isolated HCI probe")
endif()
if(GCU_STANDBY_BATTERY_TRIAL AND (NOT GCU_STANDBY_USB_LOW_CLOCK OR NOT GCU_STANDBY_GPIO_WAKE OR
        GCU_STANDBY_HCI_PROBE OR GCU_STANDBY_RADIO_TEST))
    message(FATAL_ERROR "The battery trial requires USB low clock and GPIO wake, without HCI or automatic radio tests")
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
    GCU_STANDBY_USB_LOW_CLOCK=$<BOOL:${GCU_STANDBY_USB_LOW_CLOCK}>
    GCU_STANDBY_GPIO_WAKE=$<BOOL:${GCU_STANDBY_GPIO_WAKE}>
    GCU_STANDBY_RADIO_TEST=$<BOOL:${GCU_STANDBY_RADIO_TEST}>
    GCU_STANDBY_HCI_PROBE=$<BOOL:${GCU_STANDBY_HCI_PROBE}>
    GCU_STANDBY_BATTERY_CYCLE=$<BOOL:${GCU_STANDBY_BATTERY_CYCLE}>
    GCU_STANDBY_BATTERY_TRIAL=$<BOOL:${GCU_STANDBY_BATTERY_TRIAL}>
    GCU_STANDBY_HCI_PERIPHERAL=$<BOOL:${GCU_STANDBY_HCI_PERIPHERAL}>
    GCU_STANDBY_HCI_COEXISTENCE=$<BOOL:${GCU_STANDBY_HCI_COEXISTENCE}>
    GCU_STANDBY_HCI_LONG_INQUIRY=$<BOOL:${GCU_STANDBY_HCI_LONG_INQUIRY}>
    GCU_STANDBY_HCI_POST_BLE=$<BOOL:${GCU_STANDBY_HCI_POST_BLE}>
    GCU_STANDBY_HCI_CLASSIC_FEATURES=$<BOOL:${GCU_STANDBY_HCI_CLASSIC_FEATURES}>
)
if(GCU_STANDBY_HCI_PROBE OR GCU_STANDBY_BATTERY_TRIAL)
    target_sources(gcu-r4k-standby PRIVATE radio_probe.c
        ../../library/HOJA-LIB-RP2040/src/drivers/bluetooth/hlink.c)
    target_link_libraries(gcu-r4k-standby PRIVATE pico_rand)
endif()
if(GCU_STANDBY_HCI_CLASSIC_FEATURES)
    target_sources(gcu-r4k-standby PRIVATE classic_caps.c)
endif()
pico_set_binary_type(gcu-r4k-standby no_flash)
pico_enable_stdio_uart(gcu-r4k-standby 0)
pico_enable_stdio_usb(gcu-r4k-standby 1)
pico_add_extra_outputs(gcu-r4k-standby)
