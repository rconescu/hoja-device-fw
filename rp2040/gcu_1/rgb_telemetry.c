#include "rgb_telemetry.h"

#include <stdatomic.h>
#include <stdbool.h>
#include <string.h>

_Static_assert(RGB_DRIVER_LED_COUNT == GCU_RGB_TELEMETRY_COUNT, "GCU V1 LED count changed");
_Static_assert(RGB_DRIVER_OUTPUT_FRAMES == 1, "Telemetry needs the single output frame");
_Static_assert(sizeof(rgb_s) == sizeof(uint32_t), "RGB packing changed");

// The RGB task is the only writer. USB reads atomics across the RP2040 cores.
// At idle the task performs one load, with no USB traffic or frame copies.
static atomic_uint_fast32_t pixels[GCU_RGB_TELEMETRY_COUNT];
static atomic_uint sequence;
static atomic_uint remaining_frames;
static atomic_bool valid;

void gcu_rgb_telemetry_arm(void)
{
    if (atomic_exchange(&remaining_frames, 180u) == 0u)
        atomic_store(&valid, false);
}

void gcu_rgb_telemetry_publish(const rgb_s *frame)
{
    unsigned remaining = atomic_load(&remaining_frames);
    if (!remaining || !frame) return;

    atomic_fetch_add(&sequence, 1u); // odd: writer in progress
    for (unsigned i = 0; i < GCU_RGB_TELEMETRY_COUNT; ++i)
        atomic_store(&pixels[i], frame[i].color);
    atomic_fetch_add(&sequence, 1u); // even: complete frame
    atomic_store(&valid, true);
    // Only this task decrements. A concurrent USB re-arm may lose one frame.
    atomic_fetch_sub(&remaining_frames, 1u);
}

void gcu_rgb_telemetry_reply(uint8_t out[GCU_RGB_TELEMETRY_REPLY_SIZE])
{
    memset(out, 0, GCU_RGB_TELEMETRY_REPLY_SIZE);
    out[0] = GCU_RGB_TELEMETRY_ID;
    out[1] = GCU_RGB_TELEMETRY_VERSION;
    out[3] = GCU_RGB_TELEMETRY_COUNT;
    if (!atomic_load(&valid)) return;

    uint32_t snapshot[GCU_RGB_TELEMETRY_COUNT];
    for (unsigned attempt = 0; attempt < 3u; ++attempt)
    {
        unsigned before = atomic_load(&sequence);
        if (before & 1u) continue;
        for (unsigned i = 0; i < GCU_RGB_TELEMETRY_COUNT; ++i)
            snapshot[i] = (uint32_t)atomic_load(&pixels[i]);
        unsigned after = atomic_load(&sequence);
        if (before != after || (after & 1u)) continue;
        out[2] = 1u;
        out[4] = (uint8_t)after;
        out[5] = (uint8_t)(after >> 8);
        for (unsigned i = 0; i < GCU_RGB_TELEMETRY_COUNT; ++i)
        {
            rgb_s pixel = {.color = snapshot[i]};
            out[6u + 3u*i] = pixel.r;
            out[7u + 3u*i] = pixel.g;
            out[8u + 3u*i] = pixel.b;
        }
        return;
    }
}
