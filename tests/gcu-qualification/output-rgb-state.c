#include <assert.h>
#include <stdint.h>
#include <string.h>
#include <pthread.h>

#include "../../rp2040/gcu_1/output_rgb_state.h"

static void encode(uint8_t reserved[121], uint8_t enabled, uint8_t boost, uint16_t release)
{
    memset(reserved, 0, 121);
    memcpy(reserved, "GOR1", 4);
    reserved[4] = enabled;
    reserved[5] = boost;
    reserved[6] = (uint8_t)release;
    reserved[7] = (uint8_t)(release >> 8);
    reserved[8] = 0xA5;
    for (unsigned i = 0; i < 8; ++i) reserved[8] ^= reserved[i];
}

static void *publish_reports(void *unused)
{
    (void)unused;
    for (unsigned i = 0; i < 20000u; ++i) {
        gcu_output_rgb_begin(0);
        gcu_output_rgb_stage(0, (i & 1u) ? GCU_OUTPUT_A : GCU_OUTPUT_B);
        gcu_output_rgb_end(0);
        gcu_output_rgb_accept(0);
    }
    return NULL;
}

int main(void)
{
    // The PIO X register, unlike the CPU next-word buffer, identifies the
    // report that reached the console latch. No RGB edge for partial reads.
    const uint32_t snes_idle = 0xffff0001u;
    const uint32_t snes_a = snes_idle & ~(1u << 23);
    const uint32_t snes_bx = snes_idle & ~((1u << 31) | (1u << 22));
    const uint32_t nes_idle = 0xff000000u;
    const uint32_t nes_ab = nes_idle & ~((1u << 31) | (1u << 30));
    assert(gcu_output_rgb_nesbus_mask(snes_idle, 15) == 0);
    assert(gcu_output_rgb_nesbus_mask(snes_a, 16) == 0);
    assert(gcu_output_rgb_nesbus_mask(snes_a, 15) == GCU_OUTPUT_A);
    assert(gcu_output_rgb_nesbus_mask(snes_bx, 15) ==
           (GCU_OUTPUT_B | GCU_OUTPUT_X));
    assert(gcu_output_rgb_nesbus_mask(nes_ab, 24) == 0);
    assert(gcu_output_rgb_nesbus_mask(nes_ab, 23) ==
           (GCU_OUTPUT_A | GCU_OUTPUT_B));

    uint8_t reserved[121] = {0};
    gcu_output_rgb_settings_s cfg = {.enabled = true};
    assert(!gcu_output_rgb_decode(reserved, &cfg) && !cfg.enabled);
    encode(reserved, 1, 12, 180);
    assert(gcu_output_rgb_decode(reserved, &cfg));
    assert(cfg.enabled && cfg.boost_percent == 12 && cfg.release_ms == 180);
    reserved[8] ^= 1;
    assert(!gcu_output_rgb_decode(reserved, &cfg) && !cfg.enabled);
    encode(reserved, 1, 26, 180);
    assert(!gcu_output_rgb_decode(reserved, &cfg));
    encode(reserved, 1, 12, 180);

    gcu_output_rgb_disconnect();
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, GCU_OUTPUT_A);
    // Report construction alone must never illuminate anything.
    assert(gcu_output_rgb_active() == 0 && gcu_output_rgb_take_rises() == 0);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    assert(gcu_output_rgb_active() == GCU_OUTPUT_A);
    assert(gcu_output_rgb_take_rises() == GCU_OUTPUT_A);
    // Identical accepted HID reports have no new press edge.
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, GCU_OUTPUT_A);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    assert(gcu_output_rgb_take_rises() == 0);
    // A generated report that was dropped must not change the current output.
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, GCU_OUTPUT_B);
    gcu_output_rgb_begin(0);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    assert(gcu_output_rgb_active() == GCU_OUTPUT_A);
    // Turbo-style release and re-press each pass through accepted reports.
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, 0);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    assert(gcu_output_rgb_active() == 0 && gcu_output_rgb_take_rises() == 0);
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, GCU_OUTPUT_A | GCU_OUTPUT_X);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    assert(gcu_output_rgb_take_rises() == (GCU_OUTPUT_A | GCU_OUTPUT_X));
    // A second core can publish independently; disconnect clears stale output.
    gcu_output_rgb_begin(1);
    gcu_output_rgb_stage(1, GCU_OUTPUT_Y);
    gcu_output_rgb_end(1);
    gcu_output_rgb_accept(1);
    assert(gcu_output_rgb_take_rises() == GCU_OUTPUT_Y);
    gcu_output_rgb_accept_mask(GCU_OUTPUT_B);
    assert(gcu_output_rgb_active() == GCU_OUTPUT_B);
    assert(gcu_output_rgb_take_rises() == GCU_OUTPUT_B);
    gcu_output_rgb_accept_mask(GCU_OUTPUT_B);
    assert(gcu_output_rgb_take_rises() == 0);
    gcu_output_rgb_disconnect();
    assert(gcu_output_rgb_active() == 0 && gcu_output_rgb_take_rises() == 0);
    pthread_t producer;
    assert(pthread_create(&producer, NULL, publish_reports, NULL) == 0);
    for (unsigned i = 0; i < 20000u; ++i) {
        assert((gcu_output_rgb_active() & ~GCU_OUTPUT_MASK) == 0);
        assert((gcu_output_rgb_take_rises() & ~GCU_OUTPUT_MASK) == 0);
    }
    assert(pthread_join(producer, NULL) == 0);
    return 0;
}
