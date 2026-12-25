cmake_minimum_required(VERSION 3.16)
project(gcu_rgb_rules C)
enable_testing()
add_executable(gcu_rgb_rules rgb_rules_test.c
    ../../../library/HOJA-LIB-RP2040/src/devices/animations/rgb_rules.c
    ../../../library/HOJA-LIB-RP2040/src/devices/animations/rgb_rules_config.c)
target_compile_features(gcu_rgb_rules PRIVATE c_std_11)
target_compile_options(gcu_rgb_rules PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_rgb_rules PRIVATE ../../../library/HOJA-LIB-RP2040/include)
find_package(Threads REQUIRED)
target_link_libraries(gcu_rgb_rules PRIVATE Threads::Threads)
add_test(NAME gcu_rgb_rules COMMAND gcu_rgb_rules)
