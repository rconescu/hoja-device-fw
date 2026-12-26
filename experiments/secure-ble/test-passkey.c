#include <assert.h>
#include <stddef.h>

#include "passkey_input.h"

static void digit(gcu_passkey_input_t *state, uint64_t now, unsigned value)
{
    uint16_t handle = 0;
    uint32_t passkey = 0;
    assert(value < 10);
    assert(gcu_passkey_input_feed(state, now, 0, &handle, &passkey) == GCU_PASSKEY_WAITING);
    assert(gcu_passkey_input_feed(state, now + 1, (uint16_t)(1u << value),
                                  &handle, &passkey) == GCU_PASSKEY_WAITING);
}

int main(void)
{
    gcu_passkey_input_t state = {0};
    uint16_t handle = 0;
    uint32_t passkey = 0;

    gcu_passkey_input_start(&state, 42, 1000, 1u << 0);
    assert(gcu_passkey_input_feed(&state, 1001, 1u << 0, &handle, &passkey) ==
           GCU_PASSKEY_WAITING && state.count == 0);
    digit(&state, 1010, 0);
    digit(&state, 1020, 1);
    digit(&state, 1030, 2);
    digit(&state, 1040, 3);
    digit(&state, 1050, 4);
    assert(gcu_passkey_input_feed(&state, 1060, 0, &handle, &passkey) == GCU_PASSKEY_WAITING);
    assert(gcu_passkey_input_feed(&state, 1061, 1u << 5, &handle, &passkey) ==
           GCU_PASSKEY_COMPLETE);
    assert(handle == 42 && passkey == 12345 && !state.active && state.value == 0);
    assert(gcu_passkey_input_feed(&state, 1062, 0, &handle, &passkey) ==
           GCU_PASSKEY_CANCELED);

    gcu_passkey_input_start(&state, 43, 1100, 0);
    for (unsigned i = 0; i < 5; ++i)
        digit(&state, 1110 + i * 10, 9);
    assert(gcu_passkey_input_feed(&state, 1160, 0, &handle, &passkey) == GCU_PASSKEY_WAITING);
    assert(gcu_passkey_input_feed(&state, 1161, 1u << 9, &handle, &passkey) ==
           GCU_PASSKEY_COMPLETE);
    assert(handle == 43 && passkey == 999999);

    gcu_passkey_input_start(&state, 9, 2000, 0);
    assert(gcu_passkey_input_feed(&state, 2001, (1u << 1) | (1u << 2),
                                  &handle, &passkey) == GCU_PASSKEY_WAITING);
    assert(state.count == 0); // Simultaneous digits are never guessed.
    assert(gcu_passkey_input_feed(&state, 2002, (1u << 1),
                                  &handle, &passkey) == GCU_PASSKEY_WAITING);
    assert(gcu_passkey_input_feed(&state, 2003, (1u << 1) | (1u << 3),
                                  &handle, &passkey) == GCU_PASSKEY_WAITING);
    assert(state.count == 0); // A new digit while another remains held is ambiguous.
    assert(gcu_passkey_input_feed(&state, 2004, GCU_PASSKEY_CANCEL_MASK,
                                  &handle, &passkey) == GCU_PASSKEY_CANCELED);
    assert(handle == 9 && !state.active && state.value == 0);

    gcu_passkey_input_start(&state, 10, 3000, 0);
    assert(gcu_passkey_input_feed(&state, 3000 + GCU_PASSKEY_TIMEOUT_US, 0,
                                  &handle, &passkey) == GCU_PASSKEY_TIMED_OUT);
    assert(handle == 10 && !state.active);

    gcu_passkey_input_start(&state, 11, 4000, 0);
    assert(gcu_passkey_input_feed(&state, 3999, 0, &handle, &passkey) ==
           GCU_PASSKEY_TIMED_OUT);
    assert(handle == 11 && !state.active);

    gcu_passkey_input_start(&state, 12, 5000, 0);
    gcu_passkey_input_cancel(&state);
    assert(!state.active && state.value == 0);

    gcu_passkey_input_start(&state, 13, 6000, 0);
    assert(gcu_passkey_input_feed(&state, 6001, 1u, NULL, &passkey) ==
           GCU_PASSKEY_CANCELED);
    assert(!state.active && state.value == 0);
    return 0;
}
