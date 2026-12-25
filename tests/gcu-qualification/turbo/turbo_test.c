#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "input/turbo.h"

static mapper_input_s input(bool face)
{
    mapper_input_s result = {0};
    result.presses[0] = face;
    result.inputs[0] = face ? 4095 : 0;
    result.presses[SWITCH_CODE_HOME] = true;
    result.inputs[SWITCH_CODE_HOME] = 4095;
    return result;
}

int main(void)
{
    turbo_profile_s safe = {0};
    turbo_profile_s enabled = {.face_mask = 1, .duty_percent = 50, .period_ms = 100};
    assert(turbo_profile_valid(&safe, 0));
    assert(!turbo_profile_valid(&enabled, 0));
    assert(turbo_profile_valid(&enabled, 1));
    enabled.period_ms = 39;
    assert(!turbo_profile_valid(&enabled, 1));
    enabled.period_ms = 100;
    enabled.duty_percent = 76;
    assert(!turbo_profile_valid(&enabled, 1));
    enabled.duty_percent = 50;
    enabled.face_mask = 0x10;
    assert(!turbo_profile_valid(&enabled, 1));
    enabled.face_mask = 1;

    turbo_state_s state;
    turbo_reset(&state);
    mapper_input_s report = input(true);
    turbo_apply(&state, &enabled, 1, true, 0, &report);
    assert(report.presses[0]); // Startup with a held button requires release.
    report = input(false);
    turbo_apply(&state, &enabled, 1, true, 100, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 1000, &report);
    assert(report.presses[0]);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 51000, &report);
    assert(!report.presses[0] && report.inputs[0] == 0);
    assert(report.presses[SWITCH_CODE_HOME] && report.inputs[SWITCH_CODE_HOME] == 4095);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 101000, &report);
    assert(report.presses[0] && report.inputs[0] == 4095);

    report = input(true);
    turbo_apply(&state, &enabled, 1, false, 151000, &report);
    assert(report.presses[0]); // Disconnected operation preserves physical input.
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 201000, &report);
    assert(report.presses[0]); // No turbo on an already-held button after reconnect.
    report = input(false);
    turbo_apply(&state, &enabled, 1, true, 202000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 203000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 253000, &report);
    assert(!report.presses[0]);

    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 254000, &report);
    assert(report.presses[0]); // Profile switch cancels automation.
    report = input(false);
    turbo_apply(&state, &enabled, 2, true, 255000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 256000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 256000 + TURBO_MAX_RUN_US, &report);
    assert(report.presses[0]); // A long hold reverts to ordinary input.
    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 256000 + TURBO_MAX_RUN_US + 50000, &report);
    assert(report.presses[0]);

    report = input(true);
    turbo_apply(&state, &safe, 0, true, 31000000, &report);
    assert(report.presses[0]); // Profile index zero cannot automate.
    puts("PASS bounded face turbo and cancellation");
    return 0;
}
