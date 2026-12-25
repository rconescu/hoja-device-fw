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
void nwii_api_set_extension(nwii_extension_t extension) { (void)extension; }
void rgb_send_notification(rgb_s color) { (void)color; }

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

    mapped = (mapper_input_s){0};
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(!report.remote.a && !report.remote.home && !report.nunchuk.c);
    assert(report.nunchuk.stick_x == 2048 && report.nunchuk.stick_y == 2048);
    puts("PASS production Wii input adapter preserves unautomated controls");
    return 0;
}
