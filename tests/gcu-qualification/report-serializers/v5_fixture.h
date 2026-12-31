#ifndef GCU_REPORT_V5_FIXTURE_H
#define GCU_REPORT_V5_FIXTURE_H

#include <assert.h>
#include "input/face_sequence_v5.h"

// Production V5 player, followed by each test's production report adapter.
// Output 0xff means an analog-only step; analog 0xff means digital-only.
static void v5_fixture_emit(mapper_input_s *mapped, uint8_t mode,
                            uint8_t trigger, uint8_t output,
                            uint8_t analog, uint16_t value)
{
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    macro_v5_assignment_s assignment = {
        .profile = 1, .mode = mode, .trigger_code = trigger, .count = 1
    };
    for (unsigned i = 0; i < FACE_SEQUENCE_MAX_STEPS; ++i)
        assignment.steps[i].analog_code = 0xff;
    if (output != 0xff)
        assignment.steps[0].digital_mask = UINT64_C(1) << output;
    assignment.steps[0].analog_code = analog;
    assignment.steps[0].analog_value = value;
    assignment.steps[0].duration_ms = 100;
    macro_v5_player_s player;
    assert(macro_v5_player_configure(&player, &assignment, &policy));
    *mapped = (mapper_input_s){0};
    macro_v5_player_tick(&player, 1, mode, true, 0, mapped);
    mapped->presses[trigger] = true;
    macro_v5_player_tick(&player, 1, mode, true, 1000, mapped);
    assert(!mapped->presses[trigger]);
}

#endif
