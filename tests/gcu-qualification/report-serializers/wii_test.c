#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

#include "cores/core_wii.h"
#include "input/face_automation_policy.h"
#include "input/hover.h"
#include "input/imu.h"
#include "input/mapper.h"
#include "v5_fixture.h"
#include "hoja.h"
#include "nwii_lib.h"
#include "devices/rgb.h"
#include "devices/fuelgauge.h"
#include "transport/transport.h"

static mapper_input_s mapped;
static mapper_input_s physical;
static mapper_wii_profile_t active_wii_profile = WII_PROFILE_NUNCHUK;
// A motion sensor at rest observes gravity; zero on all axes is not a valid
// resting pose for the aim fusion helper.
static imu_data_s motion = {.az = 4096};
static uint64_t now_us = 1000000;
static hoja_config_s controller_config = {
    .shipping_macro_code = {INPUT_CODE_MISC3, INPUT_CODE_UNUSED},
};

mapper_input_s mapper_get_input(void) { return mapped; }
void mapper_set_wii_profile(mapper_wii_profile_t profile) { active_wii_profile = profile; }
void dpad_translate_input(bool digital[4]) { (void)digital; }
int mapper_joystick_concat(int center, int neg, int pos)
{
    return center - neg + pos;
}
const hoja_config_s *hoja_config_get(void) { return &controller_config; }
uint64_t sys_hal_now_us(void) { return now_us += 8000; }
void imu_access_safe(imu_data_s *out) { *out = motion; }
void imu_gesture_set(const bool pressed[MOTION_GESTURE_MAX]) { (void)pressed; }
void hover_access_safe(mapper_input_s *out) { *out = physical; }
void rgb_send_notification(rgb_s color) { (void)color; }
void transport_evt_cb(tp_evt_s event) { (void)event; }
bool transport_init(core_params_s *params) { (void)params; return true; }
void imu_set_read_mode(imu_mode_t mode) { (void)mode; }
const char *fuelgauge_driver_part_code(void) { return NULL; }
void fuelgauge_get_status(fuelgauge_status_s *out) { *out = (fuelgauge_status_s){0}; }

int main(void)
{
    core_params_s params = {.transport_type = GAMEPAD_TRANSPORT_BLUETOOTH};
    assert(core_wii_init(&params)); // initializes production aim state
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

    // The Wii selects extension report mode after connection. Exercise the
    // production Nunchuk encoder after its documented hotplug/settle delay.
    const nwii_device_config_s nunchuk = {.extension = NWII_EXTENSION_NUNCHUK,
                                          .motion_plus = false};
    assert(nwii_api_init(&nunchuk));
    const uint8_t mode[] = {0x12, 0x04, 0x32};
    nwii_api_output_tunnel(mode, sizeof(mode));
    mapped.presses[WII_CODE_C] = true;
    mapped.inputs[WII_CODE_NUNCHUK_X_RIGHT] = 512;
    for (int i = 0; i < 50; ++i)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 11 && packet[0] == 0x32);
    assert(packet[3] > 0x80 && packet[4] == 0x80);
    assert((packet[8] & 0x03) == 0x01); // C held, Z released (active low)

    // The manufacturer's Power tap cycles Upright -> Sideways -> Classic.
    // A held Power is handled by its separate ship-mode macro, so keep taps
    // short and verify the selected mapper profile before Classic inputs.
    for (int tap = 0; tap < 2; ++tap) {
        physical.presses[INPUT_CODE_MISC3] = true;
        nwii_api_hook_get_input(&report);
        physical.presses[INPUT_CODE_MISC3] = false;
        nwii_api_hook_get_input(&report);
        if (tap == 0) {
            // Sideways remote axes are a direct production IMU transform.
            // Check both mapped values and final report bytes; this does not
            // model real sensor noise, fusion or radio timing.
            assert(active_wii_profile == WII_PROFILE_SIDEWAYS);
            assert(nwii_api_get_extension() == NWII_EXTENSION_NONE);
            mapped.presses[WII_CODE_EXTENSION_TOGGLE] = true;
            nwii_api_hook_get_input(&report);
            assert(nwii_api_get_extension() == NWII_EXTENSION_NUNCHUK);
            // The toggle is edge-triggered, not repeated every input report.
            nwii_api_hook_get_input(&report);
            assert(nwii_api_get_extension() == NWII_EXTENSION_NUNCHUK);
            mapped.presses[WII_CODE_EXTENSION_TOGGLE] = false;
            nwii_api_hook_get_input(&report);
            mapped.presses[WII_CODE_EXTENSION_TOGGLE] = true;
            nwii_api_hook_get_input(&report);
            assert(nwii_api_get_extension() == NWII_EXTENSION_NONE);
            mapped.presses[WII_CODE_EXTENSION_TOGGLE] = false;
            nwii_api_hook_get_input(&report);
            motion.ax = 1000;
            motion.ay = -2000;
            motion.az = 4096;
            motion.gx = 100;
            motion.gy = 200;
            motion.gz = -50;
            report = (nwii_input_s){0};
            nwii_api_hook_get_input(&report);
            assert(report.accel_x == 488 && report.accel_y == -244 && report.accel_z == 999);
            assert(fabsf(report.gyro_dps.pitch + 14.0f) < 0.01f);
            assert(fabsf(report.gyro_dps.roll + 7.0f) < 0.01f);
            assert(fabsf(report.gyro_dps.yaw + 3.5f) < 0.01f);
            const uint8_t accel_mode[] = {0x12, 0x04, 0x31};
            nwii_api_output_tunnel(accel_mode, sizeof(accel_mode));
            for (int settle = 0; settle < 50; ++settle)
                assert(nwii_api_generate_inputreport(packet, &length));
            assert(length == 6 && packet[0] == 0x31);
            assert(packet[3] == 0x92 && packet[4] == 0x7E && packet[5] == 0x9F);
            assert((packet[2] & 0x60) == 0x60); // Y/Z low bits in button byte
            motion = (imu_data_s){.az = 4096};
            nwii_api_output_tunnel(mode, sizeof(mode));
        }
    }
    assert(active_wii_profile == WII_PROFILE_CLASSIC);
    assert(nwii_api_get_extension() == NWII_EXTENSION_CLASSIC);
    mapped = (mapper_input_s){0};
    mapped.presses[WII_CODE_CC_A] = true;
    mapped.presses[WII_CODE_CC_HOME] = true;
    mapped.inputs[WII_CODE_CC_L] = 4095;
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(report.classic.a && report.classic.home && report.classic.l);
    assert(!report.classic.b && !report.classic.r && report.classic.lt == 4095);
    for (int i = 0; i < 50; ++i)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 11 && packet[0] == 0x32);
    assert((packet[7] & (0x08 | 0x20)) == 0); // HOME and L held
    assert((packet[8] & 0x10) == 0);          // A held

    // The Classic extension packs both analog triggers and the two sticks
    // across byte boundaries. Keep the manufacturer mapping and vendor
    // encoder in one test, including the click threshold and active-low L/R.
    mapped.inputs[WII_CODE_CC_L] = 3899;
    mapped.inputs[WII_CODE_CC_R] = 2048;
    mapped.inputs[WII_CODE_CC_LX_RIGHT] = 4095;
    mapped.inputs[WII_CODE_CC_RY_DOWN] = 4095;
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(!report.classic.l && !report.classic.r);
    assert(report.classic.lt == 3899 && report.classic.rt == 2048);
    assert(report.classic.ls_x == 4095 && report.classic.rs_y == 0);
    assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 11 && packet[0] == 0x32);
    assert((packet[3] & 0x3f) == 55); // Left X toward its positive limit.
    assert((packet[5] & 0x1f) == 4);  // Right Y toward its negative limit.
    assert((packet[6] & 0x1f) == 16); // Right analog trigger, half travel.
    assert((packet[7] & 0x22) == 0x22); // L/R clicks still released.

    mapped.inputs[WII_CODE_CC_L] = 4095;
    mapped.inputs[WII_CODE_CC_R] = 4095;
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(report.classic.l && report.classic.r);
    assert(nwii_api_generate_inputreport(packet, &length));
    assert((packet[5] & 0x60) == 0x60); // Left analog trigger high bits.
    assert((packet[6] & 0x1f) == 31);   // Right analog trigger full travel.
    assert((packet[7] & 0x22) == 0);    // Active-low L/R clicks.

    // Exercise every remaining report layout through the production encoder.
    // A Classic extension is attached here; 0x3D contains extension data only.
    mapped.presses[WII_CODE_A] = true;
    static const struct { uint8_t mode; uint8_t length; uint8_t extension_at; } layouts[] = {
        {0x31, 6, 0}, {0x33, 18, 0}, {0x34, 22, 3}, {0x35, 22, 6},
        {0x36, 22, 13}, {0x37, 22, 16}, {0x3D, 22, 1},
    };
    for (unsigned i = 0; i < sizeof(layouts) / sizeof(layouts[0]); ++i)
    {
        const uint8_t command[] = {0x12, 0x04, layouts[i].mode};
        nwii_api_output_tunnel(command, sizeof(command));
        for (int settle = 0; settle < 50; ++settle)
            assert(nwii_api_generate_inputreport(packet, &length));
        assert(length == layouts[i].length && packet[0] == layouts[i].mode);
        if (layouts[i].mode != 0x3D)
            assert((packet[2] & 0x08) == 0x08); // Remote A survives each layout.
        if (layouts[i].extension_at)
            assert((packet[layouts[i].extension_at] & 0x3f) == 55);
    }
    // The production aim helper synthesizes two sensor-bar dots. The vendor
    // encoder must hide them until IR is enabled and then serialize both in
    // extended mode, without inventing a third or fourth dot.
    const uint8_t ir_mode[] = {0x12, 0x04, 0x33};
    nwii_api_output_tunnel(ir_mode, sizeof(ir_mode));
    for (int settle = 0; settle < 50; ++settle)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 18 && packet[0] == 0x33);
    for (int i = 6; i < 18; ++i) assert(packet[i] == 0xFF);
    const uint8_t ir_on[] = {0x13, 0x04};
    nwii_api_output_tunnel(ir_on, sizeof(ir_on));
    for (int settle = 0; settle < 50; ++settle)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 18 && packet[0] == 0x33);
    assert(packet[6] != 0xFF && packet[9] != 0xFF);
    for (int i = 12; i < 18; ++i) assert(packet[i] == 0xFF);
    const uint8_t first_x = packet[6];
    mapped.inputs[WII_CODE_POINTER_RIGHT] = 512;
    for (int move = 0; move < 20; ++move)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(packet[0] == 0x33 && packet[6] < first_x);
    mapped.inputs[WII_CODE_POINTER_RIGHT] = 0;

    const uint8_t interleaved[] = {0x12, 0x04, 0x3E};
    nwii_api_output_tunnel(interleaved, sizeof(interleaved));
    assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 22 && packet[0] == 0x3E);
    assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 22 && packet[0] == 0x3F);

    // A long Power hold belongs to the separate shutdown macro. It must not
    // silently rotate the Wii extension/profile when released.
    physical.presses[INPUT_CODE_MISC3] = true;
    for (int held = 0; held < 102; ++held)
        nwii_api_hook_get_input(&report);
    physical.presses[INPUT_CODE_MISC3] = false;
    nwii_api_hook_get_input(&report);
    assert(active_wii_profile == WII_PROFILE_CLASSIC);
    assert(nwii_api_get_extension() == NWII_EXTENSION_CLASSIC);

    // The next short tap wraps Classic back to the original Upright profile.
    physical.presses[INPUT_CODE_MISC3] = true;
    nwii_api_hook_get_input(&report);
    physical.presses[INPUT_CODE_MISC3] = false;
    nwii_api_hook_get_input(&report);
    assert(active_wii_profile == WII_PROFILE_NUNCHUK);
    assert(nwii_api_get_extension() == NWII_EXTENSION_NUNCHUK);

    // V5 is separately scoped to each Wii layout. The ordinary remote
    // output must still reach NWII's real button packet encoder.
    v5_fixture_emit(&mapped, MACRO_V5_MODE_WII_NUNCHUK, WII_CODE_A,
                    WII_CODE_B, 0xff, 0);
    mapped.presses[WII_CODE_HOME] = true;
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(!report.remote.a && report.remote.b && report.remote.home);
    const uint8_t buttons_mode[] = {0x12, 0x04, 0x30};
    nwii_api_output_tunnel(buttons_mode, sizeof(buttons_mode));
    for (int i = 0; i < 50; ++i)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 3 && packet[0] == 0x30 && packet[2] == 0x84);

    physical.presses[INPUT_CODE_MISC3] = true;
    nwii_api_hook_get_input(&report);
    physical.presses[INPUT_CODE_MISC3] = false;
    nwii_api_hook_get_input(&report);
    assert(active_wii_profile == WII_PROFILE_SIDEWAYS);
    v5_fixture_emit(&mapped, MACRO_V5_MODE_WII_SIDEWAYS, WII_CODE_A,
                    WII_CODE_B, 0xff, 0);
    mapped.presses[WII_CODE_HOME] = true;
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(!report.remote.a && report.remote.b && report.remote.home);
    for (int i = 0; i < 50; ++i)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 3 && packet[0] == 0x30 && packet[2] == 0x84);

    physical.presses[INPUT_CODE_MISC3] = true;
    nwii_api_hook_get_input(&report);
    physical.presses[INPUT_CODE_MISC3] = false;
    nwii_api_hook_get_input(&report);
    assert(active_wii_profile == WII_PROFILE_CLASSIC);
    v5_fixture_emit(&mapped, MACRO_V5_MODE_WII_CLASSIC, WII_CODE_CC_A,
                    WII_CODE_CC_B, 0xff, 0);
    mapped.presses[WII_CODE_CC_HOME] = true;
    report = (nwii_input_s){0};
    nwii_api_hook_get_input(&report);
    assert(!report.classic.a && report.classic.b && report.classic.home);
    nwii_api_output_tunnel(mode, sizeof(mode));
    for (int i = 0; i < 50; ++i)
        assert(nwii_api_generate_inputreport(packet, &length));
    assert(length == 11 && packet[0] == 0x32 &&
           (packet[7] & 0x08) == 0 && (packet[8] & 0x40) == 0 &&
           (packet[8] & 0x10) != 0);
    puts("PASS production Wii packet preserves unautomated controls");
    return 0;
}
