#ifndef GCU_OUTPUT_RGB_TEST_DEVICE_TYPES_H
#define GCU_OUTPUT_RGB_TEST_DEVICE_TYPES_H
#include <stdint.h>
#define RGB_DRIVER_LED_COUNT 12
#define RGB_DRIVER_OUTPUT_FRAMES 1
typedef struct { uint8_t r, g, b, padding; } rgb_s;
#endif
