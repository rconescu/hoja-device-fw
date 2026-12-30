#include "output_rgb_render.h"
#include "output_rgb_state.h"

enum { GROUPS = 5, FULL = 1024 };
_Static_assert(RGB_DRIVER_LED_COUNT >= 9 && RGB_DRIVER_OUTPUT_FRAMES == 1,
               "GCU output RGB requires the fitted single-frame LED layout");
static uint16_t strength[GROUPS];
static uint32_t last_us;

void gcu_output_rgb_suppress(uint32_t now_us)
{
    for (unsigned group = 0; group < GROUPS; ++group) strength[group] = 0u;
    last_us = now_us;
    (void)gcu_output_rgb_take_rises();
}

static uint8_t boost(uint8_t value, uint8_t percent, uint16_t level)
{
    const uint32_t addition = ((uint32_t)value * percent * level + 51200u) / 102400u;
    const uint32_t result = value + addition;
    return (uint8_t)(result > 255u ? 255u : result);
}

static void group_boost(rgb_s frame[RGB_DRIVER_LED_COUNT], unsigned group,
                        uint8_t percent, uint16_t level)
{
    // Physical GCU-R4K board layout. The four stick LEDs are one group;
    // indices 4 and 9..11 are status/unused and are never touched here.
    static const uint8_t faces[4] = {7, 5, 8, 6}; // A, B, X, Y
    const unsigned first = group == 4u ? 0u : faces[group];
    const unsigned count = group == 4u ? 4u : 1u;
    for (unsigned i = first; i < first + count; ++i)
    {
        frame[i].r = boost(frame[i].r, percent, level);
        frame[i].g = boost(frame[i].g, percent, level);
        frame[i].b = boost(frame[i].b, percent, level);
    }
}

void gcu_output_rgb_render(rgb_s frame[RGB_DRIVER_LED_COUNT], uint32_t now_us,
                           const uint8_t reserved[121])
{
    gcu_output_rgb_settings_s settings;
    const bool enabled = gcu_output_rgb_decode(reserved, &settings) && settings.enabled;
    const uint8_t rises = gcu_output_rgb_take_rises();
    const uint8_t active = gcu_output_rgb_active();
    if (!enabled)
    {
        gcu_output_rgb_suppress(now_us);
        return;
    }
    const uint32_t elapsed = last_us ? now_us - last_us : 0u;
    last_us = now_us;
    const uint32_t duration = (uint32_t)settings.release_ms * 1000u;
    const uint32_t limited = elapsed > duration ? duration : elapsed;
    const uint16_t fall = (uint16_t)((limited * FULL) / duration);
    for (unsigned group = 0; group < GROUPS; ++group)
    {
        const uint8_t bit = (uint8_t)(1u << group);
        if ((active | rises) & bit)
            strength[group] = FULL;
        else
            strength[group] = strength[group] > fall ? strength[group] - fall : 0u;
        if (strength[group]) group_boost(frame, group, settings.boost_percent, strength[group]);
    }
}
