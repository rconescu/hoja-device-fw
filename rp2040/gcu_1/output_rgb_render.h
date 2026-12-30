#ifndef GCU_OUTPUT_RGB_RENDER_H
#define GCU_OUTPUT_RGB_RENDER_H

#include <stdint.h>
#include "devices_shared_types.h"

// Called only after the manufacturer's animation and brightness processing.
// Never touches the Power/status LED.
void gcu_output_rgb_render(rgb_s frame[RGB_DRIVER_LED_COUNT], uint32_t now_us,
                           const uint8_t reserved[121]);

// Discard masked presses and fade while a higher-priority indication owns the LEDs.
void gcu_output_rgb_suppress(uint32_t now_us);

#endif
