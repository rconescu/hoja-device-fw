#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "input/face_sequence.h"

static mapper_input_s chord(uint8_t face_mask)
{
    mapper_input_s mapped = {0};
    for (unsigned i = 0; i < 4; ++i)
        if (face_mask & (1u << i)) {
            mapped.presses[i] = true;
            mapped.inputs[i] = 0x0fff;
        }
    mapped.presses[INPUT_CODE_HOME] = true;
    return mapped;
}

int main(void)
{
    face_sequence_s sequence = {.trigger_mask = 0x09, .count = 3,
        .steps = {{.face_mask = 0x02, .duration_ms = 100},
                  {.face_mask = 0, .duration_ms = 50},
                  {.face_mask = 0x04, .duration_ms = 100}}};
    assert(face_sequence_valid(&sequence, 1));
    assert(!face_sequence_valid(&sequence, 0));
    face_sequence_s invalid = sequence;
    invalid.trigger_mask = 1;
    assert(!face_sequence_valid(&invalid, 1));
    invalid = sequence;
    invalid.steps[0].face_mask = 0x10;
    assert(!face_sequence_valid(&invalid, 1));
    invalid = sequence;
    invalid.steps[0].duration_ms = 19;
    assert(!face_sequence_valid(&invalid, 1));
    invalid = sequence;
    invalid.count = 9;
    assert(!face_sequence_valid(&invalid, 1));
    invalid = sequence;
    invalid.steps[3].duration_ms = 20;
    assert(!face_sequence_valid(&invalid, 1));
    invalid = sequence;
    for (unsigned i = 0; i < FACE_SEQUENCE_MAX_STEPS; ++i)
        invalid.steps[i].duration_ms = 500;
    invalid.count = FACE_SEQUENCE_MAX_STEPS;
    assert(!face_sequence_valid(&invalid, 1));

    face_sequence_state_s state;
    face_sequence_reset(&state);
    mapper_input_s mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 0, &mapped);
    assert(mapped.presses[0] && mapped.presses[3] && !mapped.presses[1]);
    mapped = chord(0);
    face_sequence_apply(&state, &sequence, 1, true, 1000, &mapped);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 2000, &mapped);
    assert(!mapped.presses[0] && mapped.presses[1] && !mapped.presses[3]);
    assert(mapped.inputs[1] == 0x0fff && mapped.presses[INPUT_CODE_HOME]);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 102000, &mapped);
    assert(!mapped.presses[0] && !mapped.presses[1] && !mapped.presses[3]);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 152000, &mapped);
    assert(mapped.presses[2] && !mapped.presses[0] && !mapped.presses[3]);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 252000, &mapped);
    assert(!mapped.presses[0] && !mapped.presses[2] && !mapped.presses[3]);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 300000, &mapped);
    assert(!mapped.presses[0] && !mapped.presses[3]); // No repeat while held.
    mapped = chord(0);
    face_sequence_apply(&state, &sequence, 1, true, 301000, &mapped);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 302000, &mapped);
    assert(mapped.presses[1]);
    mapped = chord(0x0b);
    face_sequence_apply(&state, &sequence, 1, true, 303000, &mapped);
    assert(!state.active && mapped.presses[0] && mapped.presses[1] && mapped.presses[3]);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 304000, &mapped);
    assert(!state.active && mapped.presses[0]);
    mapped = chord(0);
    face_sequence_apply(&state, &sequence, 1, true, 305000, &mapped);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 306000, &mapped);
    assert(state.active);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 2, true, 307000, &mapped);
    assert(!state.active && mapped.presses[0]);
    mapped = chord(0);
    face_sequence_apply(&state, &sequence, 2, false, 308000, &mapped);
    assert(!state.active);
    mapped = chord(0x09);
    face_sequence_apply(&state, &sequence, 1, true, 309000, &mapped);
    assert(!state.active && mapped.presses[0]);
    // Fault injection: skipped reports, other face presses and connection
    // changes must never synthesize system buttons or out-of-range values.
    uint32_t rng = 0x72a31u;
    uint64_t now = 310000;
    for (unsigned i = 0; i < 20000; ++i) {
        rng = rng * 1664525u + 1013904223u;
        now += rng % 150000u;
        bool connected = (rng & 0x1000u) != 0;
        uint8_t face = (uint8_t)(rng & 15u);
        mapped = chord(face);
        mapped.presses[INPUT_CODE_SHARE] = (rng & 0x2000u) != 0;
        bool share_before = mapped.presses[INPUT_CODE_SHARE];
        face_sequence_apply(&state, &sequence, (rng & 0x4000u) ? 1 : 0,
                            connected, now, &mapped);
        assert(mapped.presses[INPUT_CODE_HOME]);
        assert(mapped.presses[INPUT_CODE_SHARE] == share_before);
        for (unsigned j = 0; j < 4; ++j)
            assert(mapped.inputs[j] == 0 || mapped.inputs[j] == 0x0fff);
        if (!connected)
            assert(!state.active);
    }
    // Extended records can automate only Switch face, D-pad and shoulders.
    // HOME, Plus, Minus and Capture remain physical even under malformed input.
    face_sequence_s extended = {.trigger_mask = 0x09, .count = 2,
        .reserved = FACE_SEQUENCE_EXTENDED_FORMAT,
        .steps = {{.face_mask = 0x00, .reserved = 0x01, .duration_ms = 80},
                  {.face_mask = 0x10, .duration_ms = 80}}};
    assert(face_sequence_valid(&extended, 1));
    invalid = extended;
    invalid.steps[0].reserved = 0x10; // System button bit 12.
    assert(!face_sequence_valid(&invalid, 1));
    invalid = extended;
    invalid.steps[1].face_mask = 0x30; // Opposing D-pad directions.
    assert(!face_sequence_valid(&invalid, 1));
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &extended, 1, true, 0, &mapped);
    mapped = chord(0x09);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &extended, 1, true, 1000, &mapped);
    assert(mapped.presses[0] && mapped.presses[3] && !mapped.presses[8]);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &extended, 1, true, 2000, &mapped);
    mapped = chord(0x09);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &extended, 1, true, 3000, &mapped);
    assert(mapped.presses[8] && !mapped.presses[0] && !mapped.presses[3]);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &extended, 1, true, 3500, &mapped);
    extended.steps[0].reserved = 0x08; // Bit 11 is digital ZR, not ZL analog.
    mapped = chord(0x09);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &extended, 1, true, 3600, &mapped);
    assert(mapped.presses[INPUT_CODE_RT] && !mapped.presses[INPUT_CODE_LT_ANALOG]);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &extended, 1, true, 3700, &mapped);
    mapped = chord(0x09);
    mapped.presses[4] = true; // Manual D-pad cancels the macro immediately.
    face_sequence_apply_switch(&state, &extended, 1, true, 4000, &mapped);
    assert(!state.active && mapped.presses[4] && !mapped.presses[8]);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &extended, 1, true, 4100, &mapped);
    mapped = chord(0x09);
    face_sequence_apply_switch(&state, &extended, 1, true, 4200, &mapped);
    assert(!state.active && mapped.presses[INPUT_CODE_HOME]);

    // V3 assigns one physical face button to a bounded Switch-only macro.
    face_sequence_s single = {.trigger_mask = 0x01, .count = 2,
        .reserved = FACE_SEQUENCE_SINGLE_TRIGGER_FORMAT,
        .steps = {{.face_mask = 0x02, .duration_ms = 80},
                  {.face_mask = 0x04, .duration_ms = 80}}};
    assert(face_sequence_valid(&single, 1) && !face_sequence_valid(&single, 0));
    invalid = single;
    invalid.trigger_mask = 0x03; // V3 requires exactly one face trigger.
    assert(!face_sequence_valid(&invalid, 1));
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &single, 1, true, 5000, &mapped);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &single, 1, true, 6000, &mapped);
    assert(!mapped.presses[0] && mapped.presses[1] && !mapped.presses[2]);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &single, 1, true, 86000, &mapped);
    assert(mapped.presses[2] && !mapped.presses[0] && !mapped.presses[1]);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &single, 1, true, 87000, &mapped);
    assert(!state.active && !mapped.presses[2]);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &single, 1, true, 88000, &mapped);
    assert(!mapped.presses[0] && mapped.presses[1]);
    // A V3 face trigger can also emit a shared D-pad direction.
    face_sequence_s shared_dpad = single;
    shared_dpad.steps[0].face_mask = 1u << 4;
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &shared_dpad, 1, true, 89000, &mapped);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &shared_dpad, 1, true, 90000, &mapped);
    assert(!mapped.presses[0] && mapped.presses[4]);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    mapped.presses[5] = true; // V3 did not sample D-pad for its trigger.
    face_sequence_apply(&state, &shared_dpad, 1, true, 90500, &mapped);
    assert(!state.active && !mapped.presses[4] && mapped.presses[5]);
    // V4 assigns an ordinary Switch button by index without changing the
    // 36-byte record. D-pad and shoulders can trigger; system inputs cannot.
    face_sequence_s button = {.trigger_mask = 8, .count = 1,
        .reserved = FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT,
        .steps = {{.face_mask = 0x02, .duration_ms = 80}}};
    assert(face_sequence_valid(&button, 1));
    invalid = button;
    invalid.trigger_mask = 10; // Analog trigger stages need separate handling.
    assert(!face_sequence_valid(&invalid, 1));
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &button, 1, true, 90000, &mapped);
    mapped.presses[face_sequence_output_code(8)] = true;
    face_sequence_apply_switch(&state, &button, 1, true, 91000, &mapped);
    assert(mapped.presses[1] && !mapped.presses[face_sequence_output_code(8)]);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply_switch(&state, &button, 1, true, 92000, &mapped);
    mapped.presses[face_sequence_output_code(8)] = true;
    mapped.presses[INPUT_CODE_START] = true;
    face_sequence_apply_switch(&state, &button, 1, true, 93000, &mapped);
    assert(!mapped.presses[1] && mapped.presses[INPUT_CODE_START]);
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[face_sequence_output_code(8)] = true;
    face_sequence_apply(&state, &button, 1, true, 94000, &mapped);
    assert(mapped.presses[face_sequence_output_code(8)] && !mapped.presses[1]);
    // V4 face trigger and face-only steps share the V3 safe-mode path.
    button.trigger_mask = 0;
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 95000, &mapped);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 96000, &mapped);
    assert(!mapped.presses[0] && mapped.presses[1]);
    button.steps[0].face_mask = 1u << 4;
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 97000, &mapped);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 98000, &mapped);
    assert(!mapped.presses[0] && mapped.presses[4]);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    mapped.presses[5] = true; // Another direction cancels immediately.
    face_sequence_apply(&state, &button, 1, true, 99000, &mapped);
    assert(!state.active && !mapped.presses[4] && mapped.presses[5]);
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 99500, &mapped);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    mapped.presses[11] = true; // GameCube R is not Switch digital ZR.
    face_sequence_apply(&state, &button, 1, true, 99600, &mapped);
    assert(!state.active && !mapped.presses[4] && mapped.presses[11]);
    button.steps[0].face_mask = 0;
    button.steps[0].reserved = 1u << 0; // L means Start in GameCube.
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 100000, &mapped);
    mapped = chord(0x01);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 101000, &mapped);
    assert(mapped.presses[0] && !mapped.presses[8]);
    button.steps[0].reserved = 0;
    button.steps[0].face_mask = 1u << 4;
    button.trigger_mask = 4; // V4 D-pad trigger is also shared.
    face_sequence_reset(&state);
    mapped = chord(0);
    mapped.presses[INPUT_CODE_HOME] = false;
    face_sequence_apply(&state, &button, 1, true, 102000, &mapped);
    mapped.presses[4] = true;
    face_sequence_apply(&state, &button, 1, true, 103000, &mapped);
    assert(state.active && mapped.presses[4]);
    mapped.presses[4] = false;
    face_sequence_apply(&state, &button, 1, true, 104000, &mapped);
    assert(!state.active && !mapped.presses[4]);
    puts("PASS bounded face sequence and cancellation");
    return 0;
}
