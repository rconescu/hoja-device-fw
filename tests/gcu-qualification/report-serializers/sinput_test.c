#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>

#include "cores/core_sinput.h"
#include "input/face_automation_policy.h"
#include "input/face_sequence.h"
#include "input/turbo.h"
#include "input/mapper.h"
#include "v5_fixture.h"
#include "sinput_lib.h"
#include "devices/battery.h"
#include "devices/fuelgauge.h"
#include "input/imu.h"
#include "hoja.h"

extern bool _core_sinput_get_generated_report(core_report_s *out);

static mapper_input_s mapped;

mapper_input_s mapper_get_input(void) { return mapped; }
void dpad_translate_input(bool digital[4]) { (void)digital; }
int mapper_joystick_concat(int center, int neg, int pos)
{
    (void)neg;
    (void)pos;
    return center;
}
const char *battery_driver_part_code(void) { return NULL; }
const char *fuelgauge_driver_part_code(void) { return NULL; }
void battery_get_status(battery_status_s *out) { *out = (battery_status_s){0}; }
void fuelgauge_get_status(fuelgauge_status_s *out) { *out = (fuelgauge_status_s){0}; }
void imu_access_safe(imu_data_s *out) { *out = (imu_data_s){0}; }
bool cb_hoja_read_touchpads(touchpad_data_s *left, touchpad_data_s *right)
{
    (void)left;
    (void)right;
    return false;
}
uint64_t sys_hal_now_us(void) { return 0; }

static core_report_s packet(void)
{
    core_report_s report = {0};
    assert(_core_sinput_get_generated_report(&report));
    assert(report.reportformat == CORE_REPORTFORMAT_SINPUT && report.size == 64);
    assert(report.data[0] == SINPUT_INPUT_ID_INPUT);
    return report;
}

static sinput_input_s serialize(void)
{
    sinput_input_s report = {0};
    assert(sinput_api_hook_get_input(&report));
    return report;
}

static void physical(uint8_t face)
{
    mapped = (mapper_input_s){0};
    for (unsigned i = 0; i < 4; ++i) {
        mapped.presses[i] = (face & (1u << i)) != 0;
        mapped.inputs[i] = mapped.presses[i] ? 0x0fff : 0;
    }
    mapped.presses[SINPUT_CODE_START] = true;
}

int main(void)
{
    assert(face_automation_supported(CORE_REPORTFORMAT_SINPUT));
    face_sequence_s sequence = {.trigger_mask = 0x09, .count = 1,
                                .steps = {{.face_mask = 0x02, .duration_ms = 100}}};
    face_sequence_state_s sequence_state;
    face_sequence_reset(&sequence_state);
    physical(0);
    face_sequence_apply(&sequence_state, &sequence, 1, true, 0, &mapped);
    physical(0x09);
    face_sequence_apply(&sequence_state, &sequence, 1, true, 1000, &mapped);
    sinput_input_s report = serialize();
    assert(!report.buttons.south && report.buttons.east &&
           !report.buttons.west && !report.buttons.north && report.buttons.start);
    core_report_s wire = packet();
    assert(wire.data[3] == 0x02 && wire.data[5] == 0x01);

    turbo_profile_s turbo = {.face_mask = 1, .period_ms = 100, .duty_percent = 50};
    turbo_state_s turbo_state;
    turbo_reset(&turbo_state);
    physical(0);
    turbo_apply(&turbo_state, &turbo, 1, true, 0, &mapped);
    physical(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 1000, &mapped);
    report = serialize();
    assert(report.buttons.south && report.buttons.start);
    wire = packet();
    assert(wire.data[3] == 0x01 && wire.data[5] == 0x01);
    physical(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 51000, &mapped);
    report = serialize();
    assert(!report.buttons.south && report.buttons.start);
    wire = packet();
    assert(wire.data[3] == 0x00 && wire.data[5] == 0x01);

    v5_fixture_emit(&mapped, MACRO_V5_MODE_SINPUT, SINPUT_CODE_SOUTH,
                    SINPUT_CODE_EAST, 0xff, 0);
    mapped.presses[SINPUT_CODE_START] = true;
    report = serialize();
    assert(!report.buttons.south && report.buttons.east && report.buttons.start);
    wire = packet();
    assert(wire.data[3] == 0x02 && wire.data[5] == 0x01);

    puts("PASS production SInput HID packet face output");
    return 0;
}
