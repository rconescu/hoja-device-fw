#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>

#include "input/face_automation_policy.h"
#include "input/face_sequence.h"
#include "input/turbo.h"

static mapper_input_s physical(uint8_t mask)
{
    mapper_input_s mapped = {0};
    for (unsigned i = 0; i < 4; ++i) {
        mapped.presses[i] = (mask & (1u << i)) != 0;
        mapped.inputs[i] = mapped.presses[i] ? 0x0fff : 0;
    }
    mapped.presses[INPUT_CODE_HOME] = true;
    return mapped;
}

static void check_mode(core_reportformat_t format, bool allowed)
{
    assert(face_automation_supported(format) == allowed);
    turbo_profile_s turbo = {.face_mask = 1, .period_ms = 100, .duty_percent = 50};
    turbo_state_s turbo_state;
    turbo_reset(&turbo_state);
    mapper_input_s mapped = physical(0);
    turbo_apply(&turbo_state, &turbo, 1, allowed, 0, &mapped);
    mapped = physical(1);
    turbo_apply(&turbo_state, &turbo, 1, allowed, 1000, &mapped);
    mapped = physical(1);
    turbo_apply(&turbo_state, &turbo, 1, allowed, 51000, &mapped);
    assert(mapped.presses[0] == !allowed);
    assert(mapped.presses[INPUT_CODE_HOME]);

    face_sequence_s sequence = {.trigger_mask = 0x09, .count = 1,
                                .steps = {{.face_mask = 0x02, .duration_ms = 100}}};
    face_sequence_state_s sequence_state;
    face_sequence_reset(&sequence_state);
    mapped = physical(0);
    face_sequence_apply(&sequence_state, &sequence, 1, allowed, 0, &mapped);
    mapped = physical(0x09);
    face_sequence_apply(&sequence_state, &sequence, 1, allowed, 1000, &mapped);
    assert(mapped.presses[0] == !allowed &&
           mapped.presses[1] == allowed &&
           mapped.presses[3] == !allowed);
    assert(mapped.presses[INPUT_CODE_HOME]);

    // The production format gate and both single-face formats must agree.
    for (unsigned version = 0; version < 2; ++version) {
        face_sequence_s single = {
            .trigger_mask = version ? 0 : 0x01, .count = 1,
            .reserved = version ? FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT :
                                  FACE_SEQUENCE_SINGLE_TRIGGER_FORMAT,
            .steps = {{.face_mask = 0x02, .duration_ms = 100}}};
        face_sequence_reset(&sequence_state);
        mapped = physical(0);
        mapped.presses[INPUT_CODE_HOME] = false;
        if (format == CORE_REPORTFORMAT_SWPRO)
            face_sequence_apply_switch(&sequence_state, &single, 1, allowed, 0, &mapped);
        else
            face_sequence_apply(&sequence_state, &single, 1, allowed, 0, &mapped);
        mapped = physical(1);
        mapped.presses[INPUT_CODE_HOME] = false;
        if (format == CORE_REPORTFORMAT_SWPRO)
            face_sequence_apply_switch(&sequence_state, &single, 1, allowed, 1000, &mapped);
        else
            face_sequence_apply(&sequence_state, &single, 1, allowed, 1000, &mapped);
        assert(mapped.presses[0] == !allowed && mapped.presses[1] == allowed);
    }
    face_sequence_s shared_dpad = {
        .trigger_mask = 0, .count = 1,
        .reserved = FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT,
        .steps = {{.face_mask = 1u << 4, .duration_ms = 100}}};
    face_sequence_reset(&sequence_state);
    mapped = physical(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    if (format == CORE_REPORTFORMAT_SWPRO)
        face_sequence_apply_switch(&sequence_state, &shared_dpad, 1, allowed, 2000, &mapped);
    else
        face_sequence_apply(&sequence_state, &shared_dpad, 1, allowed, 2000, &mapped);
    mapped = physical(1);
    mapped.presses[INPUT_CODE_HOME] = false;
    if (format == CORE_REPORTFORMAT_SWPRO)
        face_sequence_apply_switch(&sequence_state, &shared_dpad, 1, allowed, 3000, &mapped);
    else
        face_sequence_apply(&sequence_state, &shared_dpad, 1, allowed, 3000, &mapped);
    assert(mapped.presses[4] == allowed && mapped.presses[0] == !allowed);

    shared_dpad.steps[0].face_mask = 0;
    shared_dpad.steps[0].reserved = 1u; // Bit 8 is not L in every mode.
    face_sequence_reset(&sequence_state);
    mapped = physical(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    if (format == CORE_REPORTFORMAT_SWPRO)
        face_sequence_apply_switch(&sequence_state, &shared_dpad, 1, allowed, 4000, &mapped);
    else
        face_sequence_apply(&sequence_state, &shared_dpad, 1, allowed, 4000, &mapped);
    mapped = physical(1);
    mapped.presses[INPUT_CODE_HOME] = false;
    if (format == CORE_REPORTFORMAT_SWPRO)
        face_sequence_apply_switch(&sequence_state, &shared_dpad, 1, allowed, 5000, &mapped);
    else
        face_sequence_apply(&sequence_state, &shared_dpad, 1, allowed, 5000, &mapped);
    const bool switch_mode = format == CORE_REPORTFORMAT_SWPRO;
    assert(mapped.presses[8] == switch_mode && mapped.presses[0] != switch_mode);
}

int main(void)
{
    check_mode(CORE_REPORTFORMAT_SWPRO, true);
    check_mode(CORE_REPORTFORMAT_XINPUT, true);
    check_mode(CORE_REPORTFORMAT_SLIPPI, true);
    check_mode(CORE_REPORTFORMAT_GAMECUBE, true);
    check_mode(CORE_REPORTFORMAT_SNES, true);
    check_mode(CORE_REPORTFORMAT_SINPUT, true);
    check_mode(CORE_REPORTFORMAT_N64, false);
    check_mode(CORE_REPORTFORMAT_WII, false);
    check_mode(CORE_REPORTFORMAT_UNDEFINED, false);
    check_mode(CORE_REPORTFORMAT_MAX, false);
    puts("PASS production face policy for all report formats");
    return 0;
}
