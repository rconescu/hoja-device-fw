cmake_minimum_required(VERSION 3.16)
project(gcu_console_hosts C)

enable_testing()
add_executable(gcu_console_hosts console_hosts_test.c
    ../../../library/HOJA-LIB-RP2040/src/utilities/console_hosts.c)
target_compile_features(gcu_console_hosts PRIVATE c_std_11)
target_compile_options(gcu_console_hosts PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_console_hosts PRIVATE ../../../library/HOJA-LIB-RP2040/include)
add_test(NAME gcu_console_hosts COMMAND gcu_console_hosts)
add_executable(gcu_host_control_concurrency control_concurrency_test.c
    ../../../library/HOJA-LIB-RP2040/src/utilities/console_hosts.c)
target_compile_features(gcu_host_control_concurrency PRIVATE c_std_11)
target_compile_definitions(gcu_host_control_concurrency PRIVATE HOJA_GCU_R4K_HOST_CONTROL=1)
target_compile_options(gcu_host_control_concurrency PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_host_control_concurrency PRIVATE ../../../library/HOJA-LIB-RP2040/include)
find_package(Threads REQUIRED)
target_link_libraries(gcu_host_control_concurrency PRIVATE Threads::Threads)
add_test(NAME gcu_host_control_concurrency COMMAND gcu_host_control_concurrency)
