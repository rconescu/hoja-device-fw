// Exercise the actual board startup hook and its no-wake safety gates.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "poweron_wake_host_shim.h"
#if defined(HOJA_GCU_R4K_GRIP_TRACE) && HOJA_GCU_R4K_GRIP_TRACE
#include "../../../rp2040/gcu_1/grip_trace.h"
static unsigned trace_count;
static uint8_t trace_stage;
static uint16_t trace_status;
void gcu_grip_trace_note(uint8_t event, uint8_t detail, uint16_t aux)
{
    assert(event == GCU_GRIP_TRACE_WAKE_STAGE);
    ++trace_count;
    trace_stage = detail;
    trace_status = aux;
}
#define ASSERT_STAGE(value) assert(trace_count == 1 && trace_stage == (value))
#else
#define ASSERT_STAGE(value) ((void)0)
#endif

static i2c_inst_t bus;
i2c_inst_t *i2c1 = &bus;
static boot_info_s boot;
static battery_status_s battery;
static gamepadConfig_s gamepad;
gamepadConfig_s *gamepad_config = &gamepad;
static switchpairConfig_s switchpair;
switchpairConfig_s *switchpair_config = &switchpair;
static bool classic_bond, native_bond, pmic_valid, external_power;
static bool battery_initialized;
static unsigned peek_calls, peek_succeeds_at;
static bool wake_preference_allowed;
static bool power_lost_after_sample, advertise_ok;
static radio_wake_result_t fake_radio_result;
static uint16_t mv;
static unsigned wake_calls, samples, holds, releases, bus_hz;
bool console_hosts_load(console_hosts_s *out)
{ out->selected = 0xff; return true; }
bool console_hosts_legacy_wake_allowed(const console_hosts_s *hosts,
                                       const uint8_t legacy_mac[6], const uint8_t legacy_key[16],
                                       const uint8_t active_mac[6], const uint8_t active_key[16])
{
    assert(hosts && hosts->selected == 0xff && !active_mac && !active_key);
    return wake_preference_allowed && legacy_mac[0] == 3 && legacy_key[0] == 4;
}
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
static unsigned mapper_inits, rgb_inits, rgb_ticks, pulses, clears;
static int pulse_colors[2];
static uint32_t fake_time_us;
uint32_t time_us_32(void) { return fake_time_us; }
void mapper_init(void) { ++mapper_inits; }
void rgb_init(int mode, int brightness) { assert(mode == -1 && brightness == -1); ++rgb_inits; }
void rgb_task(uint64_t timestamp) { assert(timestamp == fake_time_us); ++rgb_ticks; }
void rgb_set_pulsing(int color) { assert(pulses < 2); pulse_colors[pulses++] = color; }
void rgb_clear_pulsing(void) { ++clears; }
#endif

const boot_info_s *boot_get_info(void) { return &boot; }
void battery_get_status(battery_status_s *out) { *out = battery; }
bool battery_init_complete(void) { return battery_initialized; }
bool battery_peek_status(battery_status_s *out)
{
    ++peek_calls;
    out->connected = peek_calls >= peek_succeeds_at;
    out->plugged = external_power;
    return out->connected;
}
bool transport_bt_host_paired(int format) { assert(format == CORE_REPORTFORMAT_SWPRO); return classic_bond; }
void transport_mode_mac(uint8_t out[6], int format)
{ assert(format == CORE_REPORTFORMAT_SLIPPI); const uint8_t mac[6] = {2, 1, 2, 3, 4, 7}; memcpy(out, mac, 6); }
bool ns2_pairing_store_load(const uint8_t own[6], uint8_t host[6], uint8_t key[16])
{ assert(own[5] == 7); memset(host, 3, 6); memset(key, 4, 16); return native_bond; }
uint32_t i2c_init(i2c_inst_t *b, uint32_t hz) { assert(b == i2c1); bus_hz = hz; return hz; }
int i2c_write_timeout_us(i2c_inst_t *b, uint8_t addr, const uint8_t *data, unsigned len, bool no_stop, unsigned timeout)
{ assert(b == i2c1 && addr == 0x6a && *data == 0 && len == 1 && no_stop && timeout == 2000); return pmic_valid ? 1 : -1; }
int i2c_read_timeout_us(i2c_inst_t *b, uint8_t addr, uint8_t *data, unsigned len, bool no_stop, unsigned timeout)
{ assert(b == i2c1 && addr == 0x6a && len == 1 && !no_stop && timeout == 2000); *data = external_power ? 1 : 0; return pmic_valid ? 1 : -1; }
void gpio_put(unsigned pin, bool level) { assert(pin == 26 && !level); }
void gpio_set_dir(unsigned pin, unsigned direction)
{ assert(pin == 26); if (direction == GPIO_IN) ++releases; else { assert(direction == GPIO_OUT); ++holds; } }
void sleep_ms(unsigned delay) { assert(delay == 10 || delay == 100); }
void watchdog_update(void) {}
uint16_t radio_probe(i2c_inst_t *b, uint8_t addr, bool (*valid)(void), int mode)
{ assert(b == i2c1 && addr == 0x76 && mode == RADIO_PROBE_BATTERY && valid()); ++samples; if (power_lost_after_sample) external_power = true; return mv; }
bool radio_probe_ns2_wake(i2c_inst_t *b, uint8_t addr, bool (*valid)(void),
                          const uint8_t own[6], const uint8_t host[6], radio_wake_result_t *result)
{
    assert(b == i2c1 && addr == 0x76 && valid() && own[5] == 7 && host[0] == 3);
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    fake_time_us += RGB_TASK_INTERVAL;
    gcu_poweron_wake_rgb_tick();
    if (advertise_ok)
        gcu_poweron_wake_advertising_started();
#endif
    ++wake_calls;
    *result = fake_radio_result;
    return advertise_ok;
}
unsigned esp32_battery_percent(uint16_t volts) { return volts >= 3600 ? 25 : 5; }

#include "../../../rp2040/gcu_1/ns2_poweron_wake.c"

static void reset_case(void)
{
    boot = (boot_info_s){.reportformat = CORE_REPORTFORMAT_SWPRO,
                         .transport = GAMEPAD_TRANSPORT_BLUETOOTH, .mode_chosen = true};
    battery = (battery_status_s){.connected = true};
    battery_initialized = true;
    peek_calls = 0;
    peek_succeeds_at = 1;
    memset(gamepad.host_mac_switch, 3, sizeof(gamepad.host_mac_switch));
    memset(switchpair.link_key, 4, sizeof(switchpair.link_key));
    gamepad_config = &gamepad;
    switchpair_config = &switchpair;
    classic_bond = native_bond = pmic_valid = true;
    wake_preference_allowed = true;
    advertise_ok = true; power_lost_after_sample = false;
    fake_radio_result = (radio_wake_result_t){
        .radio_start_status = 0, .radio_identity_matches = true,
        .advertising_parameters_status = 0, .advertising_data_status = 0,
        .advertising_enable_status = 0,
    };
    external_power = false;
    mv = 4200;
    wake_calls = samples = holds = releases = bus_hz = 0;
#if defined(HOJA_GCU_R4K_GRIP_TRACE) && HOJA_GCU_R4K_GRIP_TRACE
    trace_count = 0;
    trace_stage = 0;
    trace_status = 0;
#endif
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    mapper_inits = rgb_inits = rgb_ticks = pulses = clears = fake_time_us = 0;
    memset(pulse_colors, 0, sizeof(pulse_colors));
#endif
}

int main(void)
{
    reset_case(); cb_hoja_poweron_wake();
    assert(wake_calls == 1 && samples == 1 && holds >= 2 && releases == 2 && bus_hz == 400000);
    ASSERT_STAGE(GCU_WAKE_TRACE_ADV_STARTED);
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    assert(mapper_inits == 1 && rgb_inits == 1 && rgb_ticks == 3 && pulses == 2 && clears == 1);
    assert(pulse_colors[0] == COLOR_WHITE && pulse_colors[1] == COLOR_YELLOW);
#endif
    reset_case(); boot.mode_chosen = false; cb_hoja_poweron_wake(); assert(wake_calls == 1);
    reset_case(); boot.reportformat = CORE_REPORTFORMAT_SLIPPI; cb_hoja_poweron_wake(); assert(wake_calls == 0); ASSERT_STAGE(GCU_WAKE_TRACE_MODE);
    reset_case(); boot.pairing = true; cb_hoja_poweron_wake(); assert(wake_calls == 0);
    reset_case(); boot.flags = 1; cb_hoja_poweron_wake(); assert(wake_calls == 0);
    reset_case(); battery.connected = false; cb_hoja_poweron_wake();
    assert(peek_calls == 1 && wake_calls == 1 && samples == 1);
    reset_case(); battery.connected = false; battery_initialized = false;
    cb_hoja_poweron_wake(); assert(peek_calls == 0 && wake_calls == 0); ASSERT_STAGE(GCU_WAKE_TRACE_POWER_SNAPSHOT);
    reset_case(); battery.connected = false; peek_succeeds_at = 4;
    cb_hoja_poweron_wake(); assert(peek_calls == 3 && wake_calls == 0); ASSERT_STAGE(GCU_WAKE_TRACE_POWER_SNAPSHOT);
    reset_case(); battery.connected = false; external_power = true;
    cb_hoja_poweron_wake(); assert(peek_calls == 1 && wake_calls == 0);
    reset_case(); battery.plugged = true; cb_hoja_poweron_wake(); assert(wake_calls == 0);
    reset_case(); classic_bond = false; cb_hoja_poweron_wake(); assert(wake_calls == 0); ASSERT_STAGE(GCU_WAKE_TRACE_CLASSIC_BOND);
    reset_case(); native_bond = false; cb_hoja_poweron_wake(); assert(wake_calls == 0); ASSERT_STAGE(GCU_WAKE_TRACE_NATIVE_BOND);
    reset_case(); gamepad.host_mac_switch[0] = 4; cb_hoja_poweron_wake(); assert(wake_calls == 0);
    reset_case(); gamepad_config = NULL; cb_hoja_poweron_wake(); assert(wake_calls == 0);
#if defined(HOJA_GCU_R4K_HOST_MANUAL) && HOJA_GCU_R4K_HOST_MANUAL
    reset_case(); wake_preference_allowed = false; cb_hoja_poweron_wake();
    assert(wake_calls == 0 && samples == 0);
    reset_case(); switchpair_config = NULL; cb_hoja_poweron_wake();
    assert(wake_calls == 0 && samples == 0);
#endif
    reset_case(); external_power = true; cb_hoja_poweron_wake(); assert(wake_calls == 0);
    reset_case(); pmic_valid = false; cb_hoja_poweron_wake(); assert(wake_calls == 0); ASSERT_STAGE(GCU_WAKE_TRACE_PMIC_SOURCE);
    reset_case(); mv = 3550; cb_hoja_poweron_wake(); assert(wake_calls == 0 && bus_hz == 400000); ASSERT_STAGE(GCU_WAKE_TRACE_BATTERY_RESERVE);
#if defined(HOJA_GCU_R4K_GRIP_TRACE) && HOJA_GCU_R4K_GRIP_TRACE
    assert(trace_status == 3550);
#endif
    reset_case(); mv = 2950; cb_hoja_poweron_wake(); assert(wake_calls == 0);
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    assert(mapper_inits == 0 && rgb_inits == 0 && rgb_ticks == 0 && pulses == 0 && clears == 0);
#endif
    reset_case(); power_lost_after_sample = true; cb_hoja_poweron_wake();
    assert(wake_calls == 0 && bus_hz == 400000);
    reset_case(); advertise_ok = false; fake_radio_result.radio_start_status = -1;
    fake_radio_result.advertising_enable_status = -1; cb_hoja_poweron_wake();
    assert(wake_calls == 1 && bus_hz == 400000);
    ASSERT_STAGE(GCU_WAKE_TRACE_RADIO_START);
#if defined(HOJA_GCU_R4K_GRIP_TRACE) && HOJA_GCU_R4K_GRIP_TRACE
    assert(trace_status == 0xffff);
    reset_case(); advertise_ok = false; fake_radio_result.radio_identity_matches = false;
    fake_radio_result.advertising_enable_status = -1; cb_hoja_poweron_wake();
    ASSERT_STAGE(GCU_WAKE_TRACE_HCI_IDENTITY_UNCONFIRMED);
    reset_case(); advertise_ok = false; fake_radio_result.advertising_parameters_status = 12;
    fake_radio_result.advertising_enable_status = -1; cb_hoja_poweron_wake();
    ASSERT_STAGE(GCU_WAKE_TRACE_ADV_PARAMETERS); assert(trace_status == 12);
    reset_case(); advertise_ok = false; fake_radio_result.advertising_data_status = 18;
    fake_radio_result.advertising_enable_status = -1; cb_hoja_poweron_wake();
    ASSERT_STAGE(GCU_WAKE_TRACE_ADV_DATA); assert(trace_status == 18);
    reset_case(); advertise_ok = false; fake_radio_result.advertising_enable_status = 7;
    cb_hoja_poweron_wake(); ASSERT_STAGE(GCU_WAKE_TRACE_ADV_ENABLE);
    assert(trace_status == 7);
#endif
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    assert(pulses == 1 && pulse_colors[0] == COLOR_WHITE && clears == 1);
#endif
    puts("PASS power-on wake startup safety gates");
    return 0;
}
