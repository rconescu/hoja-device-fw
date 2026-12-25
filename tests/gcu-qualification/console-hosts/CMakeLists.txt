cmake_minimum_required(VERSION 3.16)
project(gcu_console_hosts C)

enable_testing()
add_executable(gcu_console_hosts console_hosts_test.c
    ../../../library/HOJA-LIB-RP2040/src/utilities/console_hosts.c)
target_compile_features(gcu_console_hosts PRIVATE c_std_11)
target_compile_options(gcu_console_hosts PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_console_hosts PRIVATE ../../../library/HOJA-LIB-RP2040/include)
add_test(NAME gcu_console_hosts COMMAND gcu_console_hosts)
