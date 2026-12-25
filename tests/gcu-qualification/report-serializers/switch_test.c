#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>

#include "cores/core_switch.h"
#include "input/face_automation_policy.h"
#include "input/face_sequence.h"
#include "input/turbo.h"
#include "input/mapper.h"
#include "ns_lib.h"
#include "ns_lib_config.h"
#include "input/imu.h"
#include "utilities/settings.h"
#include "transport/transport.h"

extern bool _core_switch_get_generated_report(core_report_s *out);

static mapper_input_s mapped;
static gamepadConfig_s gamepad_settings;
static switchpairConfig_s switchpair_settings;
gamepadConfig_s *gamepad_config = &gamepad_settings;
switchpairConfig_s *switchpair_config = &switchpair_settings;

mapper_input_s mapper_get_input(void) { return mapped; }
void dpad_translate_input(bool digital[4]) { (void)digital; }
int mapper_joystick_concat(int center, int neg, int pos)
{
    (void)neg;
    (void)pos;
    return center;
}
void imu_gesture_set(const bool gestures[4]) { (void)gestures; }
void imu_access_safe(imu_data_s *out) { *out = (imu_data_s){0}; }
void imu_quaternion_history_access_safe(ns_motion_history_s *out)
{
    *out = (ns_motion_history_s){0};
}
void sys_hal_time_ms(uint64_t *out) { *out = 100; }
uint32_t sys_hal_random(void) { return 1; }
void settings_commit_blocks(void) { assert(false); }
void imu_set_read_mode(imu_mode_t mode) { (void)mode; assert(false); }
void transport_evt_cb(tp_evt_s event) { (void)event; assert(false); }
void ns_api_hook_get_powerstatus(ns_powerstatus_s *out)
{
    *out = (ns_powerstatus_s){0};
}

static core_report_s packet(void)
{
    core_report_s report = {0};
    assert(_core_switch_get_generated_report(&report));
    assert(report.reportformat == CORE_REPORTFORMAT_SWPRO && report.size == 64);
    assert(report.data[0] == NS_INPUT_REPORT_ID_FULL);
    return report;
}

static ns_input_s serialize(void)
{
    ns_input_s report = {0};
    ns_api_hook_get_input(&report);
    return report;
}

static void physical(uint8_t face)
{
    mapped = (mapper_input_s){0};
    for (unsigned i = 0; i < 4; ++i) {
        mapped.presses[i] = (face & (1u << i)) != 0;
        mapped.inputs[i] = mapped.presses[i] ? 0x0fff : 0;
    }
    mapped.presses[SWITCH_CODE_HOME] = true;
}

int main(void)
{
    ns_device_config_s config = {.type = NS_DEVTYPE_PROCON, .transport = NS_TRANSPORT_BTC};
    assert(ns_config_set(&config) == NS_CONFIG_OK);
    assert(face_automation_supported(CORE_REPORTFORMAT_SWPRO));
    face_sequence_s sequence = {.trigger_mask = 0x09, .count = 1,
                                .steps = {{.face_mask = 0x02, .duration_ms = 100}}};
    face_sequence_state_s sequence_state;
    face_sequence_reset(&sequence_state);
    physical(0);
    face_sequence_apply(&sequence_state, &sequence, 1, true, 0, &mapped);
    physical(0x09);
    face_sequence_apply(&sequence_state, &sequence, 1, true, 1000, &mapped);
    ns_input_s report = serialize();
    assert(!report.a && report.b && !report.x && !report.y && report.home);
    core_report_s wire = packet();
    assert(wire.data[3] == 0x04 && wire.data[4] == 0x10);

    turbo_profile_s turbo = {.face_mask = 1, .period_ms = 100, .duty_percent = 50};
    turbo_state_s turbo_state;
    turbo_reset(&turbo_state);
    physical(0);
    turbo_apply(&turbo_state, &turbo, 1, true, 0, &mapped);
    physical(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 1000, &mapped);
    report = serialize();
    assert(report.a && report.home);
    wire = packet();
    assert(wire.data[3] == 0x08 && wire.data[4] == 0x10);
    physical(1);
    turbo_apply(&turbo_state, &turbo, 1, true, 51000, &mapped);
    report = serialize();
    assert(!report.a && report.home);
    wire = packet();
    assert(wire.data[3] == 0x00 && wire.data[4] == 0x10);

    puts("PASS production Switch HID packet face output");
    return 0;
}
