#ifndef GCU_OUTPUT_RGB_RENDER_H
#define GCU_OUTPUT_RGB_RENDER_H

#include <stdint.h>
#include "devices_shared_types.h"

// Called only after the manufacturer's animation and brightness processing.
// Never touches the Power/status LED.
void gcu_output_rgb_render(rgb_s frame[RGB_DRIVER_LED_COUNT], uint32_t now_us,
                           const uint8_t reserved[121]);

#endif
