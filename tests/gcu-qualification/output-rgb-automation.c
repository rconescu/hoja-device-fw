#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#include "input/turbo.h"
#include "input/face_sequence.h"
#include "output_rgb_state.h"

static mapper_input_s face(uint8_t mask)
{
    mapper_input_s input = {0};
    for (unsigned bit = 0; bit < 4; ++bit)
        if (mask & (1u << bit)) {
            input.presses[bit] = true;
            input.inputs[bit] = 4095;
        }
    return input;
}

// The test presents mapped logical Switch outputs to the same report
// admission boundary used by the transport. Physical-to-logical remapping
// happens before this point in the production mapper.
static uint8_t accept(const mapper_input_s *mapped)
{
    uint8_t mask = 0;
    for (unsigned bit = 0; bit < 4; ++bit)
        if (mapped->presses[bit]) mask |= (uint8_t)(1u << bit);
    gcu_output_rgb_begin(0);
    gcu_output_rgb_stage(0, mask);
    gcu_output_rgb_end(0);
    gcu_output_rgb_accept(0);
    return gcu_output_rgb_take_rises();
}

int main(void)
{
    gcu_output_rgb_disconnect();

    // A physical A mapped to logical B lights only B after report admission.
    mapper_input_s mapped = face(1u << SWITCH_CODE_B);
    assert(accept(&mapped) == GCU_OUTPUT_B);
    assert(accept(&mapped) == 0); // Repeated HID report is not another edge.
    mapped = face(0);
    assert(accept(&mapped) == 0);

    turbo_profile_s turbo = {.face_mask = 1u, .duty_percent = 50, .period_ms = 100};
    turbo_state_s turbo_state;
    turbo_reset(&turbo_state);
    mapped = face(0);
    turbo_apply(&turbo_state, &turbo, 1, true, 0, &mapped);
    assert(accept(&mapped) == 0);
    mapped = face(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 1000, &mapped);
    assert(accept(&mapped) == GCU_OUTPUT_A);
    mapped = face(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 2000, &mapped);
    assert(accept(&mapped) == 0);
    mapped = face(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 51000, &mapped);
    assert(accept(&mapped) == 0 && !(gcu_output_rgb_active() & GCU_OUTPUT_A));
    mapped = face(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 101000, &mapped);
    assert(accept(&mapped) == GCU_OUTPUT_A);
    mapped = face(0);
    turbo_apply(&turbo_state, &turbo, 1, true, 102000, &mapped);
    assert(accept(&mapped) == 0);

    // The production sequence engine emits B, releases it, then X. The
    // lighting follows those logical outputs, including the blank interval.
    face_sequence_s sequence = {.trigger_mask = 0x09u, .count = 3,
        .steps = {{.face_mask = 0x02u, .duration_ms = 100},
                  {.face_mask = 0, .duration_ms = 50},
                  {.face_mask = 0x04u, .duration_ms = 100}}};
    assert(face_sequence_valid(&sequence, 1));
    face_sequence_state_s macro_state;
    face_sequence_reset(&macro_state);
    mapped = face(0);
    face_sequence_apply_switch(&macro_state, &sequence, 1, true, 0, &mapped);
    assert(accept(&mapped) == 0);
    mapped = face(0x09u);
    face_sequence_apply_switch(&macro_state, &sequence, 1, true, 1000, &mapped);
    assert(accept(&mapped) == GCU_OUTPUT_B);
    mapped = face(0x09u);
    face_sequence_apply_switch(&macro_state, &sequence, 1, true, 2000, &mapped);
    assert(accept(&mapped) == 0);
    mapped = face(0x09u);
    face_sequence_apply_switch(&macro_state, &sequence, 1, true, 101000, &mapped);
    assert(accept(&mapped) == 0 && gcu_output_rgb_active() == 0);
    mapped = face(0x09u);
    face_sequence_apply_switch(&macro_state, &sequence, 1, true, 151000, &mapped);
    assert(accept(&mapped) == GCU_OUTPUT_X);
    mapped = face(0x09u);
    face_sequence_apply_switch(&macro_state, &sequence, 1, true, 251000, &mapped);
    assert(accept(&mapped) == 0 && gcu_output_rgb_active() == 0);

    // The V4 face-only path uses the same accepted logical output and RGB
    // transition in compatible non-Switch report modes.
    sequence = (face_sequence_s){.trigger_mask = 0, .count = 1,
        .reserved = FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT,
        .steps = {{.face_mask = 0x02u, .duration_ms = 100}}};
    face_sequence_reset(&macro_state);
    mapped = face(0);
    face_sequence_apply(&macro_state, &sequence, 1, true, 0, &mapped);
    assert(accept(&mapped) == 0);
    mapped = face(1);
    face_sequence_apply(&macro_state, &sequence, 1, true, 1000, &mapped);
    assert(accept(&mapped) == GCU_OUTPUT_B);
    assert(accept(&mapped) == 0);
    puts("PASS production turbo/macro output lighting transitions");
    return 0;
}
