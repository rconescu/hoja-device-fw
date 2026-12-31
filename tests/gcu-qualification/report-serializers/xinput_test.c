#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>

#include "cores/core_xinput.h"
#include "input/face_automation_policy.h"
#include "input/face_sequence.h"
#include "input/turbo.h"
#include "input/mapper.h"
#include "v5_fixture.h"

extern bool _core_xinput_get_generated_report(core_report_s *out);

static mapper_input_s mapped;

mapper_input_s mapper_get_input(void) { return mapped; }
void dpad_translate_input(bool digital[4]) { (void)digital; }
int mapper_joystick_concat(int center, int neg, int pos)
{
    (void)neg;
    (void)pos;
    return center;
}

static core_xinput_report_s serialize(void)
{
    core_report_s report = {0};
    assert(_core_xinput_get_generated_report(&report));
    assert(report.reportformat == CORE_REPORTFORMAT_XINPUT);
    assert(report.size == CORE_XINPUT_REPORT_LEN);
    return *(const core_xinput_report_s *)report.data;
}

static void physical(uint8_t face)
{
    mapped = (mapper_input_s){0};
    for (unsigned i = 0; i < 4; ++i) {
        mapped.presses[i] = (face & (1u << i)) != 0;
        mapped.inputs[i] = mapped.presses[i] ? 0x0fff : 0;
    }
    mapped.presses[XINPUT_CODE_START] = true;
}

int main(void)
{
    assert(face_automation_supported(CORE_REPORTFORMAT_XINPUT));
    face_sequence_s sequence = {.trigger_mask = 0x09, .count = 1,
                                .steps = {{.face_mask = 0x02, .duration_ms = 100}}};
    face_sequence_state_s sequence_state;
    face_sequence_reset(&sequence_state);
    physical(0);
    face_sequence_apply(&sequence_state, &sequence, 1, true, 0, &mapped);
    physical(0x09);
    face_sequence_apply(&sequence_state, &sequence, 1, true, 1000, &mapped);
    core_xinput_report_s report = serialize();
    assert(!report.button_a && report.button_b && !report.button_x &&
           !report.button_y && report.button_menu);

    turbo_profile_s turbo = {.face_mask = 1, .period_ms = 100, .duty_percent = 50};
    turbo_state_s turbo_state;
    turbo_reset(&turbo_state);
    physical(0);
    turbo_apply(&turbo_state, &turbo, 1, true, 0, &mapped);
    physical(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 1000, &mapped);
    report = serialize();
    assert(report.button_a && report.button_menu);
    physical(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 51000, &mapped);
    report = serialize();
    assert(!report.button_a && report.button_menu);

    v5_fixture_emit(&mapped, MACRO_V5_MODE_XINPUT, XINPUT_CODE_A,
                    XINPUT_CODE_B, 0xff, 0);
    mapped.presses[XINPUT_CODE_START] = true;
    report = serialize();
    assert(!report.button_a && report.button_b && report.button_menu);

    puts("PASS production XInput serialized face output");
    return 0;
}
