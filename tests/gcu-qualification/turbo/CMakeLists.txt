cmake_minimum_required(VERSION 3.16)
project(gcu_turbo C)
enable_testing()
add_executable(gcu_turbo turbo_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/turbo.c)
target_compile_features(gcu_turbo PRIVATE c_std_11)
target_compile_options(gcu_turbo PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_turbo PRIVATE ../../../library/HOJA-LIB-RP2040/include)
add_test(NAME gcu_turbo COMMAND gcu_turbo)
add_executable(gcu_turbo_runtime turbo_runtime_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/turbo.c
    ../../../library/HOJA-LIB-RP2040/src/input/turbo_runtime.c
    ../../../library/HOJA-LIB-RP2040/src/input/turbo_config.c)
target_compile_features(gcu_turbo_runtime PRIVATE c_std_11)
target_compile_definitions(gcu_turbo_runtime PRIVATE HOJA_GCU_R4K_TURBO=1)
target_compile_options(gcu_turbo_runtime PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_turbo_runtime PRIVATE ../../../library/HOJA-LIB-RP2040/include)
find_package(Threads REQUIRED)
target_link_libraries(gcu_turbo_runtime PRIVATE Threads::Threads)
add_test(NAME gcu_turbo_runtime COMMAND gcu_turbo_runtime)
add_executable(gcu_turbo_host_fail turbo_runtime_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/turbo.c
    ../../../library/HOJA-LIB-RP2040/src/input/turbo_runtime.c
    ../../../library/HOJA-LIB-RP2040/src/input/turbo_config.c)
target_compile_features(gcu_turbo_host_fail PRIVATE c_std_11)
target_compile_definitions(gcu_turbo_host_fail PRIVATE HOJA_GCU_R4K_TURBO=1
    HOJA_GCU_R4K_HOST_PROFILE=1)
target_compile_options(gcu_turbo_host_fail PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_turbo_host_fail PRIVATE ../../../library/HOJA-LIB-RP2040/include)
target_link_libraries(gcu_turbo_host_fail PRIVATE Threads::Threads)
add_test(NAME gcu_turbo_host_fail COMMAND gcu_turbo_host_fail)
