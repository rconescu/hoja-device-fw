// Executes the unmodified production dongle link-slot function on a host.
// The fake peer models local queue admission, not RF or console reception.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#define HOJA_GCU_R4K_OUTPUT_RGB 1
#define BT_HAL_DONGLE_ROOM_FOR_TWO_US 2500u
#define BT_HAL_DONGLE_INTERVAL_MIN_US 1000u
#define BLE_CONFIG_REPORT_INTERVAL_US 4000u
#define DONGLE_LINK_IN_REPORT 3u
#define FLOSS_OK 0
#define FLOSS_ERR_BUSY 1

typedef int floss_err_t;
static struct { uint16_t report_interval_us; } _link_cfg;
static bool _dongle_last_tick_app, _dongle_built, _dongle_have_report;
static uint8_t _dongle_report[4];
static uint16_t _dongle_report_len;
static uint16_t _dongle_link_iv;
static bool app_pending, adopted, link_busy, ble_active;
static uint16_t peer_interval;
static uint8_t generated, staged, accepted;
static unsigned generated_count, app_count, send_count, sent_count, accept_count;

static bool _bt_hal_dongle_send_app(void)
{
    if (!app_pending) return false;
    app_pending = false;
    ++app_count;
    return true;
}
static void _bt_hal_dongle_build(void)
{
    staged = generated;
    _dongle_report[0] = generated;
    _dongle_report_len = 1;
    _dongle_built = true;
    _dongle_have_report = true;
    ++generated_count;
}
static bool dongle_api_gamepad_adopted(void) { return adopted; }
static floss_err_t floss_link_set_input(uint8_t channel, const uint8_t *data,
                                        uint8_t length)
{
    assert(channel == DONGLE_LINK_IN_REPORT && length == 1u && data);
    ++send_count;
    return link_busy ? FLOSS_ERR_BUSY : FLOSS_OK;
}
static unsigned sys_hal_core_num(void) { return 0; }
static void gcu_output_rgb_accept(unsigned core)
{
    assert(core == 0u);
    accepted = staged;
    ++accept_count;
}
static void tasks_mark_sent(void) { ++sent_count; }
static uint16_t dongle_api_gamepad_link_interval_us(void) { return peer_interval; }
static bool ble_config_active(void) { return ble_active; }

#include "generated-dongle-output-rgb.inc"

static void reset(void)
{
    _link_cfg.report_interval_us = 1000;
    _dongle_last_tick_app = false;
    _dongle_built = _dongle_have_report = false;
    _dongle_link_iv = 1000;
    app_pending = link_busy = ble_active = false;
    adopted = true;
    peer_interval = 0;
    generated = staged = accepted = 0;
    generated_count = app_count = send_count = sent_count = accept_count = 0;
}

int main(void)
{
    reset();
    generated = 1;
    _bt_hal_dongle_tick();
    assert(accepted == 1 && accept_count == 1 && sent_count == 1);
    generated = 0;
    _bt_hal_dongle_tick();
    assert(accepted == 0 && accept_count == 2); // Logical release is sent.

    reset();
    app_pending = true;
    generated = 1;
    _bt_hal_dongle_tick();
    assert(app_count == 1 && send_count == 0 && accept_count == 0);
    generated = 2;
    _bt_hal_dongle_tick();
    assert(send_count == 1 && accepted == 2 && accept_count == 1);
    assert(app_count == 1 && !_dongle_last_tick_app);

    reset();
    // A prebuilt frame dropped for a configuration-app slot must not light
    // its old output on the next tick; the next build uses current input.
    _dongle_built = _dongle_have_report = true;
    _dongle_report[0] = staged = 7;
    _dongle_report_len = 1;
    app_pending = true;
    _bt_hal_dongle_tick();
    assert(accept_count == 0 && !_dongle_built && !_dongle_have_report);
    generated = 8;
    _bt_hal_dongle_tick();
    assert(accepted == 8 && accept_count == 1);

    reset();
    generated = 1;
    link_busy = true;
    _bt_hal_dongle_tick();
    assert(send_count == 1 && accept_count == 0 && sent_count == 0);
    link_busy = false;
    generated = 2;
    _bt_hal_dongle_tick();
    assert(accepted == 2 && accept_count == 1 && sent_count == 1);

    reset();
    _link_cfg.report_interval_us = 3000;
    app_pending = true;
    generated = 3;
    _bt_hal_dongle_tick();
    assert(app_count == 1 && sent_count == 1 && accepted == 3);
    peer_interval = 500;
    _bt_hal_dongle_tick();
    assert(_dongle_link_iv == BT_HAL_DONGLE_INTERVAL_MIN_US);
    ble_active = true;
    _bt_hal_dongle_tick();
    assert(_link_cfg.report_interval_us == BLE_CONFIG_REPORT_INTERVAL_US);
    puts("Production dongle output-RGB slot test: pass");
    return 0;
}
