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

static void check_skipped_edges(uint16_t period_ms, uint8_t duty)
{
    turbo_profile_s enabled = {.face_mask = 1, .duty_percent = duty,
                               .period_ms = period_ms};
    turbo_state_s state;
    turbo_reset(&state);
    mapper_input_s report = input(false);
    turbo_apply(&state, &enabled, 1, true, 0, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 1000, &report);
    assert(report.presses[0]);
    uint32_t rng = 0x491e5u;
    uint64_t now = 1000;
    const uint32_t period_us = (uint32_t)period_ms * 1000u;
    const uint32_t on_us = period_us * duty / 100u;
    for (unsigned i = 0; i < 1000; ++i)
    {
        rng = rng * 1664525u + 1013904223u;
        now += 1u + (rng % 280000u);
        if (now - 1000u >= TURBO_MAX_RUN_US)
            break;
        report = input(true);
        turbo_apply(&state, &enabled, 1, true, now, &report);
        assert(report.presses[0] == ((now - 1000u) % period_us < on_us));
        assert(report.presses[SWITCH_CODE_HOME]);
    }
}

static void check_toggle(void)
{
    turbo_profile_s toggle = {.face_mask = 1u | TURBO_TOGGLE_MODE,
                              .duty_percent = 50, .period_ms = 100};
    assert(turbo_profile_valid(&toggle, 1));
    toggle.face_mask = TURBO_TOGGLE_MODE;
    assert(!turbo_profile_valid(&toggle, 1));
    toggle.face_mask |= 1u;
    assert(!turbo_profile_valid(&toggle, 0));

    turbo_state_s state;
    turbo_reset(&state);
    mapper_input_s report = input(false);
    turbo_apply(&state, &toggle, 1, true, 0, &report);
    report = input(true);
    turbo_apply(&state, &toggle, 1, true, 1000, &report);
    assert(report.presses[0]);
    report = input(false);
    turbo_apply(&state, &toggle, 1, true, 51000, &report);
    assert(!report.presses[0] && report.presses[SWITCH_CODE_HOME]);
    report = input(false);
    turbo_apply(&state, &toggle, 1, true, 101000, &report);
    assert(report.presses[0]); // Repeats after physical release.
    report = input(true);
    turbo_apply(&state, &toggle, 1, true, 102000, &report);
    assert(!report.presses[0]); // A second press cancels immediately.
    report = input(true);
    turbo_apply(&state, &toggle, 1, true, 202000, &report);
    assert(!report.presses[0]); // Cancellation press stays suppressed.
    report = input(false);
    turbo_apply(&state, &toggle, 1, true, 203000, &report);
    report = input(true);
    turbo_apply(&state, &toggle, 1, true, 204000, &report);
    assert(report.presses[0]);
    report = input(false);
    turbo_apply(&state, &toggle, 1, true, 204000 + TURBO_MAX_RUN_US, &report);
    assert(!report.presses[0]); // 30-second limit stops a latched repeat.
    report = input(false);
    turbo_apply(&state, &toggle, 1, true, 204000 + TURBO_MAX_RUN_US + 100000, &report);
    assert(!report.presses[0]);

    report = input(true);
    turbo_apply(&state, &toggle, 1, true, 31000000, &report);
    assert(report.presses[0]);
    report = input(false);
    turbo_apply(&state, &toggle, 1, false, 31001000, &report);
    assert(!report.presses[0]);
    report = input(false);
    turbo_apply(&state, &toggle, 1, true, 31002000, &report);
    assert(!report.presses[0]); // Disconnect cancels latch.
    report = input(true);
    turbo_apply(&state, &toggle, 1, true, 31003000, &report);
    report = input(false);
    turbo_apply(&state, &toggle, 2, true, 31004000, &report);
    assert(!report.presses[0]); // Profile change cancels latch.
    report = input(true);
    turbo_apply(&state, &toggle, 2, true, 31005000, &report);
    report = input(false);
    turbo_apply(&state, &toggle, 2, true, 1, &report);
    assert(!report.presses[0]); // Time reversal also cancels.
}

int main(void)
{
    check_toggle();
    check_skipped_edges(40, 25);
    check_skipped_edges(100, 50);
    check_skipped_edges(250, 75);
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
    turbo_apply(&state, &enabled, 1, true, 150999, &report);
    assert(report.presses[0]); // Last microsecond of the on phase.
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 151000, &report);
    assert(!report.presses[0]);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 411000, &report);
    assert(report.presses[0]); // Missed cycles do not require a catch-up loop.
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 478000, &report);
    assert(!report.presses[0]);

    report = input(true);
    turbo_apply(&state, &enabled, 1, false, 479000, &report);
    assert(report.presses[0]); // Disconnected operation preserves physical input.
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 480000, &report);
    assert(report.presses[0]); // No turbo on an already-held button after reconnect.
    report = input(false);
    turbo_apply(&state, &enabled, 1, true, 481000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 482000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 1, true, 532000, &report);
    assert(!report.presses[0]);

    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 533000, &report);
    assert(report.presses[0]); // Profile switch cancels automation.
    report = input(false);
    turbo_apply(&state, &enabled, 2, true, 534000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 535000, &report);
    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 535000 + TURBO_MAX_RUN_US, &report);
    assert(report.presses[0]); // A long hold reverts to ordinary input.
    report = input(true);
    turbo_apply(&state, &enabled, 2, true, 535000 + TURBO_MAX_RUN_US + 50000, &report);
    assert(report.presses[0]);

    report = input(true);
    turbo_apply(&state, &safe, 0, true, 31000000, &report);
    assert(report.presses[0]); // Profile index zero cannot automate.
    puts("PASS bounded face turbo and cancellation");
    return 0;
}
