#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "cores/core_wii.h"
#include "input/face_automation_policy.h"
#include "input/hover.h"
#include "input/imu.h"
#include "input/mapper.h"
#include "hoja.h"
#include "nwii_lib.h"
#include "devices/rgb.h"
#include "devices/fuelgauge.h"
#include "transport/transport.h"

static mapper_input_s mapped;
static uint64_t now_us = 1000000;

mapper_input_s mapper_get_input(void) { return mapped; }
void mapper_set_wii_profile(mapper_wii_profile_t profile) { (void)profile; }
void dpad_translate_input(bool digital[4]) { (void)digital; }
int mapper_joystick_concat(int center, int neg, int pos)
{
    return center - neg + pos;
}
const hoja_config_s *hoja_config_get(void) { return NULL; }
uint64_t sys_hal_now_us(void) { return now_us += 8000; }
void imu_access_safe(imu_data_s *out) { *out = (imu_data_s){0}; }
void imu_gesture_set(const bool pressed[MOTION_GESTURE_MAX]) { (void)pressed; }
void hover_access_safe(mapper_input_s *out) { *out = (mapper_input_s){0}; }
void rgb_send_notification(rgb_s color) { (void)color; }
void transport_evt_cb(tp_evt_s event) { (void)event; }
const char *fuelgauge_driver_part_code(void) { return NULL; }
void fuelgauge_get_status(fuelgauge_status_s *out) { *out = (fuelgauge_status_s){0}; }

int main(void)
{
    // Wii's first four mapped slots have remote/extension meanings. The
    // optional face engines must never synthesize these outputs.
    assert(!face_automation_supported(CORE_REPORTFORMAT_WII));

    mapped.presses[WII_CODE_A] = true;
    mapped.presses[WII_CODE_HOME] = true;
    mapped.presses[WII_CODE_UP] = true;
    mapped.presses[WII_CODE_C] = true;
    mapped.inputs[WII_CODE_NUNCHUK_X_RIGHT] = 512;
    nwii_input_s report = {0};
    nwii_api_hook_get_input(&report);
    assert(report.remote.a && report.remote.home && report.remote.up);
    assert(!report.remote.b && !report.remote.down);
    assert(report.nunchuk.c && !report.nunchuk.z);
    assert(report.nunchuk.stick_x == 2560 && report.nunchuk.stick_y == 2048);

    assert(nwii_api_init(NULL));
    uint8_t packet[NWII_INPUT_REPORT_MAX] = {0};
    uint8_t length = 0;
    assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 3 && packet[0] == 0x30);
    assert(packet[1] == 0x08 && packet[2] == (0x08 | 0x80));

    mapped = (mapper_input_s){0};
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(!report.remote.a && !report.remote.home && !report.nunchuk.c);
    assert(report.nunchuk.stick_x == 2048 && report.nunchuk.stick_y == 2048);
    assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 3 && packet[0] == 0x30 && packet[1] == 0 && packet[2] == 0);
    puts("PASS production Wii packet preserves unautomated controls");
    return 0;
}
