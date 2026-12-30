#include <assert.h>
#include <stdint.h>
#include <string.h>
#include "../../rp2040/gcu_1/output_rgb_render.h"
#include "../../rp2040/gcu_1/output_rgb_state.h"

static void config(uint8_t bytes[121])
{
    memset(bytes, 0, 121);
    memcpy(bytes, "GOR1", 4);
    bytes[4] = 1; bytes[5] = 20; bytes[6] = 100;
    bytes[8] = 0xA5;
    for (unsigned i = 0; i < 8; ++i) bytes[8] ^= bytes[i];
}

static void frame(rgb_s leds[RGB_DRIVER_LED_COUNT])
{
    for (unsigned i = 0; i < RGB_DRIVER_LED_COUNT; ++i)
        leds[i] = (rgb_s){.r = 100, .g = 50, .b = 25};
}

int main(void)
{
    uint8_t setting[121]; config(setting);
    rgb_s leds[RGB_DRIVER_LED_COUNT];
    gcu_output_rgb_disconnect();
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, GCU_OUTPUT_A);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    frame(leds);
    gcu_output_rgb_render(leds, 100000u, setting);
    assert(leds[7].r == 120 && leds[7].g == 60 && leds[7].b == 30);
    assert(leds[5].r == 100 && leds[4].r == 100 && leds[0].r == 100);
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, 0);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    frame(leds);
    gcu_output_rgb_render(leds, 150000u, setting);
    assert(leds[7].r > 100 && leds[7].r < 120);
    frame(leds);
    gcu_output_rgb_render(leds, 201000u, setting);
    assert(leds[7].r == 100);
    // A new accepted pulse is shown even if the release occurred between frames.
    gcu_output_rgb_begin(0); gcu_output_rgb_stage(0, GCU_OUTPUT_LSTICK);
    gcu_output_rgb_end(0); gcu_output_rgb_accept(0);
    gcu_output_rgb_begin(0); gcu_output_rgb_stage(0, 0);
    gcu_output_rgb_end(0); gcu_output_rgb_accept(0);
    frame(leds);
    gcu_output_rgb_render(leds, 202000u, setting);
    for (unsigned i = 0; i < 4; ++i) assert(leds[i].r == 120);
    assert(leds[4].r == 100);
    // No glow is synthesized when the manufacturer's configured color is off.
    frame(leds);
    leds[0] = (rgb_s){0};
    gcu_output_rgb_render(leds, 202500u, setting);
    assert(leds[0].r == 0 && leds[0].g == 0 && leds[0].b == 0);
    setting[8] ^= 1;
    frame(leds);
    gcu_output_rgb_render(leds, 203000u, setting);
    assert(leds[0].r == 100); // invalid config fails closed
    // Charging, fault, or update priority must not retain an old fade.
    config(setting);
    gcu_output_rgb_begin(0); gcu_output_rgb_stage(0, GCU_OUTPUT_B);
    gcu_output_rgb_end(0); gcu_output_rgb_accept(0);
    frame(leds);
    gcu_output_rgb_render(leds, 300000u, setting);
    assert(leds[5].r == 120);
    gcu_output_rgb_begin(0); gcu_output_rgb_stage(0, 0);
    gcu_output_rgb_end(0); gcu_output_rgb_accept(0);
    gcu_output_rgb_suppress(301000u);
    frame(leds);
    gcu_output_rgb_render(leds, 302000u, setting);
    assert(leds[5].r == 100);
    assert(gcu_output_rgb_take_rises() == 0);
    return 0;
}
