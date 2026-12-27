target_compile_definitions(${PROJECT_NAME} PRIVATE
    # GD25Q80: 1 MB of flash, not the 2 MB the Pico board file assumes
    PICO_FLASH_SIZE_BYTES=0x100000
)

# This file is included twice (early for build options, last for publish steps)
get_property(_gcu1_seen TARGET ${PROJECT_NAME} PROPERTY HOJA_BOARD_CMAKE_SEEN)
set_property(TARGET ${PROJECT_NAME} PROPERTY HOJA_BOARD_CMAKE_SEEN ON)

# FLOSS on the RP2040, with the ESP32 HCI bridge as its controller
if(NOT _gcu1_seen)
hoja_use_floss(${PROJECT_NAME})
option(HOJA_GCU_R4K_RGB_RULES "Opt-in per-profile RGB background rules" OFF)
if(HOJA_GCU_R4K_RGB_RULES)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_RGB_RULES=1)
endif()
option(HOJA_GCU_R4K_HOST_CONFIG "Opt-in read-only host metadata over configuration transport" OFF)
if(HOJA_GCU_R4K_HOST_CONFIG)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_CONFIG=1)
endif()
option(HOJA_GCU_R4K_HOST_FORGET_SYNC "Opt-in HHL Switch forget synchronization with host database" OFF)
if(HOJA_GCU_R4K_HOST_FORGET_SYNC)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_FORGET_SYNC=1)
endif()
option(HOJA_GCU_R4K_HOST_CAPTURE "Opt-in deferred Classic pairing capture after HHL settings save" OFF)
if(HOJA_GCU_R4K_HOST_CAPTURE)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_CAPTURE=1)
endif()
option(HOJA_GCU_R4K_HOST_CONTROL "Opt-in queued host selection and owner confirmation commands" OFF)
if(HOJA_GCU_R4K_HOST_CONTROL)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_CONTROL=1)
endif()
option(HOJA_GCU_R4K_HOST_SLOT_GUARD "Opt-in guard against secondary bond replacing HHL legacy host" OFF)
if(HOJA_GCU_R4K_HOST_SLOT_GUARD)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_SLOT_GUARD=1)
endif()
option(HOJA_GCU_R4K_HOST_MANUAL "Opt-in manual Classic host override" OFF)
if(HOJA_GCU_R4K_HOST_MANUAL)
    if(NOT HOJA_GCU_R4K_HOST_SLOT_GUARD OR NOT HOJA_GCU_R4K_HOST_CONTROL)
        message(FATAL_ERROR "Manual host routing requires slot guard and owner controls")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_MANUAL=1)
endif()
option(HOJA_GCU_R4K_HOST_AUTO "Opt-in bounded automatic Classic host paging" OFF)
if(HOJA_GCU_R4K_HOST_AUTO)
    if(NOT HOJA_GCU_R4K_HOST_MANUAL)
        message(FATAL_ERROR "Automatic host paging requires manual routing and its slot guard")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_AUTO=1)
endif()
option(HOJA_GCU_R4K_HOST_PROFILE "Opt-in confirmed-host profile application" OFF)
if(HOJA_GCU_R4K_HOST_PROFILE)
    if(NOT HOJA_GCU_R4K_HOST_SLOT_GUARD)
        message(FATAL_ERROR "Host profile application requires exact-bond slot guard")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_HOST_PROFILE=1)
endif()
option(HOJA_GCU_R4K_PROFILE_SNAPSHOT "Opt-in read-only saved-profile snapshot for private backup" OFF)
if(HOJA_GCU_R4K_PROFILE_SNAPSHOT)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_PROFILE_SNAPSHOT=1)
endif()
option(HOJA_GCU_R4K_PROFILE_RESTORE "Experimental guarded inactive-profile restore" OFF)
if(HOJA_GCU_R4K_PROFILE_RESTORE)
    if(NOT HOJA_GCU_R4K_PROFILE_SNAPSHOT)
        message(FATAL_ERROR "Profile restore requires read-only profile snapshot support")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_PROFILE_RESTORE=1)
endif()
option(HOJA_GCU_R4K_TURBO "Opt-in bounded face-button turbo; profile zero always safe" OFF)
if(HOJA_GCU_R4K_TURBO)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_TURBO=1)
endif()
option(HOJA_GCU_R4K_FACE_SEQUENCE "Experimental bounded face sequences; disabled until configured" OFF)
if(HOJA_GCU_R4K_FACE_SEQUENCE)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_FACE_SEQUENCE=1)
endif()
option(HOJA_GCU_R4K_RECONNECT_GRACE "Bench: keep Switch compatibility reconnect alive after link loss" OFF)
if(HOJA_GCU_R4K_RECONNECT_GRACE)
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_RECONNECT_GRACE=1)
endif()
option(HOJA_GCU_R4K_GRIP_SHUTDOWN "Experimental: shut down after an explicit host-terminated Switch ACL" OFF)
if(HOJA_GCU_R4K_GRIP_SHUTDOWN)
    if(NOT HOJA_GCU_R4K_RECONNECT_GRACE)
        message(FATAL_ERROR "Grip shutdown requires reconnect grace")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_GRIP_SHUTDOWN=1)
endif()
option(HOJA_GCU_R4K_NATIVE_WAKE "Opt-in powered HOME standby and own-identity wake handoff" OFF)
if(HOJA_GCU_R4K_NATIVE_WAKE)
    if(NOT HOJA_GCU_R4K_RECONNECT_GRACE OR NOT HOJA_NS2_USB_ENROLL)
        message(FATAL_ERROR "Native wake requires reconnect grace and persistent USB enrollment")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_NATIVE_WAKE=1)
    target_include_directories(${PROJECT_NAME} PRIVATE ${CMAKE_SOURCE_DIR}/../recovery/ram-standby)
    target_sources(${PROJECT_NAME} PRIVATE
        ${CMAKE_CURRENT_LIST_DIR}/ns2_powered_standby.c
        ${CMAKE_CURRENT_LIST_DIR}/wake_radio.c)
endif()
option(HOJA_GCU_R4K_POWERON_WAKE "Opt-in native wake on explicit battery Switch startup" OFF)
if(HOJA_GCU_R4K_POWERON_WAKE)
    if(HOJA_GCU_R4K_NATIVE_WAKE OR NOT HOJA_GCU_R4K_RECONNECT_GRACE OR NOT HOJA_NS2_USB_ENROLL)
        message(FATAL_ERROR "Power-on wake requires reconnect grace and native enrollment, not powered HOME standby")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE HOJA_GCU_R4K_POWERON_WAKE=1)
    set(HOJA_GCU_R4K_WAKE_WINDOW_MS 9000 CACHE STRING "Native wake advertising window in milliseconds; shorten only for isolated physical trials")
    if(HOJA_GCU_R4K_WAKE_WINDOW_MS LESS 1000 OR HOJA_GCU_R4K_WAKE_WINDOW_MS GREATER 9000)
        message(FATAL_ERROR "HOJA_GCU_R4K_WAKE_WINDOW_MS must be within 1000..9000")
    endif()
    target_compile_definitions(${PROJECT_NAME} PRIVATE GCU_NS2_WAKE_ADVERTISE_MS=${HOJA_GCU_R4K_WAKE_WINDOW_MS})
    option(HOJA_GCU_R4K_WAKE_EARLY_RGB "Experimental: show configured RGB while native wake advertising runs" OFF)
    if(HOJA_GCU_R4K_WAKE_EARLY_RGB)
        target_compile_definitions(${PROJECT_NAME} PRIVATE GCU_POWERON_WAKE_EARLY_RGB=1)
    endif()
    target_include_directories(${PROJECT_NAME} PRIVATE ${CMAKE_SOURCE_DIR}/../recovery/ram-standby)
    target_sources(${PROJECT_NAME} PRIVATE
        ${CMAKE_CURRENT_LIST_DIR}/ns2_poweron_wake.c
        ${CMAKE_CURRENT_LIST_DIR}/wake_radio.c)
endif()
# The HOJA bootloader in front of the firmware (updates over the air, WinUSB update mode). No radio
# region: the radio is the ESP32, with its own firmware.
hoja_use_bootloader(${PROJECT_NAME} "GCU 1" 0x100000 0 RGB_PIN 27 RGB_LEDS 9)
endif()

# Released as the GCU R4K. Those units look for updates under builds/gcu_r4k, so publish there too,
# from the last include, once the UF2 exists.
if(_gcu1_seen)
add_custom_command(TARGET ${PROJECT_NAME}
    POST_BUILD
    COMMAND ${CMAKE_COMMAND}
    -DSOURCE_DIR=${CMAKE_CURRENT_SOURCE_DIR}
    -DUF2_SOURCE=${HOJA_BUILD_DIR}/${PROJECT_NAME}.uf2
    -DBIN_SOURCE=${HOJA_BUILD_DIR}/${PROJECT_NAME}.bin
    -DUF2_TARGET=${BUILDS_DIR}/gcu_r4k
    -DBIN_TARGET=${BUILDS_DIR}/gcu_r4k
    -DMANIFEST_TARGET=${BUILDS_DIR}/gcu_r4k
    -DTARGET_NAME=gcu_r4k
    -P ${SCRIPTS_DIR}/manifest.cmake
    COMMENT "Publishing ${PROJECT_NAME} for GCU R4K units"
    WORKING_DIRECTORY ${CMAKE_CURRENT_LIST_DIR}
)
endif()
