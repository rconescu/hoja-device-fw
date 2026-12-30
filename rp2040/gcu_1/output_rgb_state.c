#include "output_rgb_state.h"

#include <stdatomic.h>
#include <string.h>

static atomic_uchar candidate[2];
static atomic_bool candidate_valid[2];
static atomic_bool candidate_armed[2];
static atomic_uchar accepted;
static atomic_uchar rises;

bool gcu_output_rgb_decode(const uint8_t reserved[121], gcu_output_rgb_settings_s *out)
{
    if (!out) return false;
    *out = (gcu_output_rgb_settings_s){0};
    if (!reserved || memcmp(reserved, "GOR1", 4) != 0) return false;
    uint8_t check = 0xA5u;
    for (unsigned i = 0; i < 8; ++i) check ^= reserved[i];
    const uint16_t release_ms = (uint16_t)reserved[6] | ((uint16_t)reserved[7] << 8);
    if (reserved[8] != check || reserved[4] > 1u ||
        reserved[5] < 5u || reserved[5] > 25u ||
        release_ms < 50u || release_ms > 500u)
        return false;
    *out = (gcu_output_rgb_settings_s){
        .enabled = reserved[4] != 0u,
        .boost_percent = reserved[5],
        .release_ms = release_ms,
    };
    return true;
}

void gcu_output_rgb_begin(unsigned core)
{
    if (core < 2u)
    {
        atomic_store_explicit(&candidate_valid[core], false, memory_order_release);
        atomic_store_explicit(&candidate_armed[core], true, memory_order_release);
    }
}

void gcu_output_rgb_stage(unsigned core, uint8_t mask)
{
    if (core >= 2u || !atomic_load_explicit(&candidate_armed[core], memory_order_acquire)) return;
    atomic_store_explicit(&candidate[core], mask & GCU_OUTPUT_MASK, memory_order_relaxed);
    atomic_store_explicit(&candidate_valid[core], true, memory_order_release);
}

void gcu_output_rgb_end(unsigned core)
{
    if (core < 2u)
        atomic_store_explicit(&candidate_armed[core], false, memory_order_release);
}

void gcu_output_rgb_accept(unsigned core)
{
    if (core >= 2u || !atomic_exchange_explicit(&candidate_valid[core], false,
                                                 memory_order_acq_rel)) return;
    const uint8_t mask = atomic_load_explicit(&candidate[core], memory_order_relaxed);
    gcu_output_rgb_accept_mask(mask);
}

void gcu_output_rgb_accept_mask(uint8_t mask)
{
    mask &= GCU_OUTPUT_MASK;
    const uint8_t previous = atomic_exchange_explicit(&accepted, mask, memory_order_acq_rel);
    const uint8_t edge = mask & (uint8_t)~previous;
    if (edge) atomic_fetch_or_explicit(&rises, edge, memory_order_release);
}

uint8_t gcu_output_rgb_nesbus_mask(uint32_t word, uint32_t remaining_clocks)
{
    if (word & 1u) // SNES: A/X are bits 23/22, Y/B are bits 30/31.
    {
        if (remaining_clocks > 15u) return 0u; // fewer than 16 clocks
        return ((word & (1u << 23)) ? 0u : GCU_OUTPUT_A) |
               ((word & (1u << 31)) ? 0u : GCU_OUTPUT_B) |
               ((word & (1u << 22)) ? 0u : GCU_OUTPUT_X) |
               ((word & (1u << 30)) ? 0u : GCU_OUTPUT_Y);
    }
    if (remaining_clocks > 23u) return 0u; // fewer than 8 NES clocks
    return ((word & (1u << 31)) ? 0u : GCU_OUTPUT_A) |
           ((word & (1u << 30)) ? 0u : GCU_OUTPUT_B);
}

void gcu_output_rgb_disconnect(void)
{
    for (unsigned core = 0; core < 2u; ++core)
    {
        atomic_store_explicit(&candidate_valid[core], false, memory_order_release);
        atomic_store_explicit(&candidate_armed[core], false, memory_order_release);
    }
    atomic_store_explicit(&accepted, 0u, memory_order_release);
    atomic_store_explicit(&rises, 0u, memory_order_release);
}

uint8_t gcu_output_rgb_active(void)
{
    return atomic_load_explicit(&accepted, memory_order_acquire);
}

uint8_t gcu_output_rgb_take_rises(void)
{
    return atomic_exchange_explicit(&rises, 0u, memory_order_acq_rel);
}
