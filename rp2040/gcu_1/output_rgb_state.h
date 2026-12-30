#ifndef GCU_OUTPUT_RGB_STATE_H
#define GCU_OUTPUT_RGB_STATE_H

#include <stdbool.h>
#include <stdint.h>

// One bit per physical illuminated group: A, B, X, Y, left stick.
enum { GCU_OUTPUT_A = 1u, GCU_OUTPUT_B = 2u, GCU_OUTPUT_X = 4u,
       GCU_OUTPUT_Y = 8u, GCU_OUTPUT_LSTICK = 16u, GCU_OUTPUT_MASK = 31u };

// Versioned extension in rgbConfig_s.reserved. Missing or invalid data
// disables the effect and leaves the manufacturer's RGB behavior intact.
typedef struct {
    bool enabled;
    uint8_t boost_percent; // 5..25
    uint16_t release_ms;   // 50..500
} gcu_output_rgb_settings_s;

bool gcu_output_rgb_decode(const uint8_t reserved[121], gcu_output_rgb_settings_s *out);
void gcu_output_rgb_begin(unsigned core);
void gcu_output_rgb_stage(unsigned core, uint8_t mask);
void gcu_output_rgb_end(unsigned core);
void gcu_output_rgb_accept(unsigned core);
// For polled legacy buses, publish the mask decoded from the actual reply.
void gcu_output_rgb_accept_mask(uint8_t mask);
// Decode an active-low NES/SNES PIO word only after a complete console clock.
// Bit 0 is an internal mode tag in the unused padding below the wire data.
uint8_t gcu_output_rgb_nesbus_mask(uint32_t word, uint32_t remaining_clocks);
void gcu_output_rgb_disconnect(void);
uint8_t gcu_output_rgb_active(void);
uint8_t gcu_output_rgb_take_rises(void);

#endif
