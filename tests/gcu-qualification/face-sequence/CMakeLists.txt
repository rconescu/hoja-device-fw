cmake_minimum_required(VERSION 3.16)
project(gcu_face_sequence C)
enable_testing()
add_executable(gcu_face_sequence face_sequence_test.c
    ../../../library/HOJA-LIB-RP2040/src/input/face_sequence.c)
target_compile_features(gcu_face_sequence PRIVATE c_std_11)
target_compile_options(gcu_face_sequence PRIVATE -Wall -Wextra -Werror)
target_include_directories(gcu_face_sequence PRIVATE ../../../library/HOJA-LIB-RP2040/include)
add_test(NAME gcu_face_sequence COMMAND gcu_face_sequence)
