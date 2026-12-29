#ifndef GCU_RGB_TELEMETRY_H
#define GCU_RGB_TELEMETRY_H

#include <stdint.h>
#include "devices_shared_types.h"

#define GCU_RGB_TELEMETRY_ID 0xB9u
#define GCU_RGB_TELEMETRY_VERSION 1u
#define GCU_RGB_TELEMETRY_COUNT 12u
#define GCU_RGB_TELEMETRY_REPLY_SIZE (6u + GCU_RGB_TELEMETRY_COUNT * 3u)

// The snapshot is the post-brightness frame requested from the LED driver,
// not an optical measurement of the LEDs. No settings or flash are touched.
void gcu_rgb_telemetry_arm(void);
void gcu_rgb_telemetry_publish(const rgb_s *frame);
void gcu_rgb_telemetry_reply(uint8_t out[GCU_RGB_TELEMETRY_REPLY_SIZE]);

#endif
