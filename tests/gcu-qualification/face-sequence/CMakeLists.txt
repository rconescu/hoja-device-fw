cmake_minimum_required(VERSION 3.16)
project(gcu_face_sequence C)
enable_testing()
add_executable(gcu_face_sequence face_sequence_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence.c)
target_compile_features(gcu_face_sequence PRIVATE c_std_11)
target_compile_options(gcu_face_sequence PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_face_sequence PRIVATE ../../../library/HOJA-LIB-RP2040/include)
add_test(NAME gcu_face_sequence COMMAND gcu_face_sequence)

find_package(Threads REQUIRED)
add_executable(gcu_face_sequence_runtime runtime_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_v5.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_runtime.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_config.c)
target_compile_features(gcu_face_sequence_runtime PRIVATE c_std_11)
target_compile_options(gcu_face_sequence_runtime PRIVATE -Wall -Wextra -Werror)
target_compile_definitions(gcu_face_sequence_runtime PRIVATE HOJA_GCU_R4K_FACE_SEQUENCE=1)
target_include_directories(gcu_face_sequence_runtime PRIVATE
    ../../../library/HOJA-LIB-RP2040/include ../../../rp2040/gcu_1)
target_link_libraries(gcu_face_sequence_runtime PRIVATE Threads::Threads)
add_test(NAME gcu_face_sequence_runtime COMMAND gcu_face_sequence_runtime)
add_executable(gcu_face_sequence_host_fail runtime_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_v5.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_runtime.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_config.c)
target_compile_features(gcu_face_sequence_host_fail PRIVATE c_std_11)
target_compile_options(gcu_face_sequence_host_fail PRIVATE -Wall -Wextra -Werror)
target_compile_definitions(gcu_face_sequence_host_fail PRIVATE HOJA_GCU_R4K_FACE_SEQUENCE=1
    HOJA_GCU_R4K_HOST_PROFILE=1)
target_include_directories(gcu_face_sequence_host_fail PRIVATE
    ../../../library/HOJA-LIB-RP2040/include ../../../rp2040/gcu_1)
target_link_libraries(gcu_face_sequence_host_fail PRIVATE Threads::Threads)
add_test(NAME gcu_face_sequence_host_fail COMMAND gcu_face_sequence_host_fail)
add_executable(gcu_face_sequence_v5_candidate v5_candidate_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_v5.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence.c)
target_compile_features(gcu_face_sequence_v5_candidate PRIVATE c_std_11)
target_compile_options(gcu_face_sequence_v5_candidate PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_face_sequence_v5_candidate PRIVATE
    ../../../library/HOJA-LIB-RP2040/include ../../../rp2040/gcu_1)
add_test(NAME gcu_face_sequence_v5_candidate COMMAND gcu_face_sequence_v5_candidate)
add_executable(gcu_face_sequence_v5_runtime v5_runtime_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_v5.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_v5_runtime.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence.c)
target_compile_features(gcu_face_sequence_v5_runtime PRIVATE c_std_11)
target_compile_options(gcu_face_sequence_v5_runtime PRIVATE -Wall -Wextra -Werror)
target_compile_definitions(gcu_face_sequence_v5_runtime PRIVATE
    HOJA_GCU_R4K_FACE_SEQUENCE_V5=1 HOJA_GCU_R4K_HOST_PROFILE=1)
target_include_directories(gcu_face_sequence_v5_runtime PRIVATE
    ../../../library/HOJA-LIB-RP2040/include ../../../rp2040/gcu_1)
add_test(NAME gcu_face_sequence_v5_runtime COMMAND gcu_face_sequence_v5_runtime)
add_test(NAME gcu_face_sequence_v5_runtime_empty COMMAND gcu_face_sequence_v5_runtime empty)
add_test(NAME gcu_face_sequence_v5_runtime_invalid COMMAND gcu_face_sequence_v5_runtime invalid)
add_executable(gcu_face_sequence_v5_config v5_config_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_v5.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_runtime.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_config.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence_v5_config.c)
target_compile_features(gcu_face_sequence_v5_config PRIVATE c_std_11)
target_compile_options(gcu_face_sequence_v5_config PRIVATE -Wall -Wextra -Werror)
target_compile_definitions(gcu_face_sequence_v5_config PRIVATE
    HOJA_GCU_R4K_FACE_SEQUENCE=1 HOJA_GCU_R4K_FACE_SEQUENCE_V5=1)
target_include_directories(gcu_face_sequence_v5_config PRIVATE
    ../../../library/HOJA-LIB-RP2040/include ../../../rp2040/gcu_1)
add_test(NAME gcu_face_sequence_v5_config COMMAND gcu_face_sequence_v5_config)
