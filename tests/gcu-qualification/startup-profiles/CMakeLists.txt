cmake_minimum_required(VERSION 3.16)
project(gcu_startup_profiles C)
enable_testing()
add_executable(gcu_startup_profiles startup_profiles_test.c
    ../../../library/HOJA-LIB-RP2040/src/utilities/startup_profiles.c)
target_compile_features(gcu_startup_profiles PRIVATE c_std_11)
target_compile_options(gcu_startup_profiles PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_startup_profiles PRIVATE ../../../library/HOJA-LIB-RP2040/include)
add_test(NAME gcu_startup_profiles COMMAND gcu_startup_profiles)
