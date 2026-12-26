#include <assert.h>
#include <setjmp.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

#define GCU_STANDBY_HOST_TEST 1
#include "../../../rp2040/gcu_1/ns2_powered_standby.c"

static jmp_buf reboot_jump;
static uint32_t now_ms, home_at, home_until, power_at, usb_at;
static bool has_bond, wake_ok, pmic_error, immediate_wake;
static bool selected_host_allowed;
static uint16_t sample_mv, wake_mv;
static unsigned battery_samples, wake_attempts, boot_writes;
static boot_memory_s next_boot;
static i2c_inst_t bus;
i2c_inst_t *i2c1 = &bus;
static gamepadConfig_s gamepad = {{3, 3, 3, 3, 3, 3}};
static switchpairConfig_s switchpair = {{4, 4, 4, 4, 4, 4, 4, 4,
                                          4, 4, 4, 4, 4, 4, 4, 4}};
gamepadConfig_s *gamepad_config = &gamepad;
switchpairConfig_s *switchpair_config = &switchpair;
bool console_hosts_load(console_hosts_s *out)
{ out->selected = 0; return true; }
bool console_hosts_legacy_wake_allowed(const console_hosts_s *hosts,
                                       const uint8_t legacy_mac[6], const uint8_t legacy_key[16],
                                       const uint8_t active_mac[6], const uint8_t active_key[16])
{
    assert((!hosts || hosts->selected == 0) && !active_mac && !active_key);
    return selected_host_allowed && legacy_mac[0] == 3 && legacy_key[0] == 4;
}

void i2c_init(i2c_inst_t *b, uint32_t rate) { assert(b == i2c1 && rate == 100000); }
void gpio_set_function(unsigned pin, unsigned fn) { assert((pin == 22 || pin == 23) && fn == GPIO_FUNC_I2C); }
void gpio_set_dir(unsigned pin, unsigned dir) { assert(pin == BLUETOOTH_DRIVER_ENABLE_PIN && dir <= 1); }
void gpio_put(unsigned pin, bool value) { assert((pin == BLUETOOTH_DRIVER_ENABLE_PIN && !value) || (pin == PGPIO_SCAN_C && !value)); }
bool gpio_get(unsigned pin)
{
    if (pin == PGPIO_BUTTON_MODE) return now_ms < power_at;
    assert(pin == PGPIO_PUSH_I);
    return !(now_ms >= home_at && now_ms < home_until);
}
int i2c_write_timeout_us(i2c_inst_t *b, uint8_t addr, const uint8_t *p, size_t n, bool repeat, uint32_t timeout)
{ assert(b == i2c1 && addr == PMIC_ADDR && *p == 0 && n == 1 && repeat && timeout == 2000); return pmic_error ? -1 : 1; }
int i2c_read_timeout_us(i2c_inst_t *b, uint8_t addr, uint8_t *p, size_t n, bool repeat, uint32_t timeout)
{ assert(b == i2c1 && addr == PMIC_ADDR && n == 1 && !repeat && timeout == 2000); *p = now_ms >= usb_at ? 1 : 0; return pmic_error ? -1 : 1; }
void sleep_ms(unsigned ms) { now_ms += ms; assert(now_ms < 305000); }
void watchdog_update(void) {}
void set_sys_clock_48mhz(void) {}
void clock_stop(unsigned clock) { assert(clock == clk_adc || clock == clk_rtc); }
absolute_time_t make_timeout_time_ms(unsigned ms) { return now_ms + ms; }
bool time_reached(absolute_time_t deadline) { return now_ms >= deadline; }
void transport_mode_mac(uint8_t out[6], unsigned mode)
{ assert(mode == CORE_REPORTFORMAT_SLIPPI); const uint8_t mac[6] = {2, 1, 2, 3, 4, 7}; memcpy(out, mac, 6); }
bool ns2_pairing_store_load(const uint8_t dev[6], uint8_t host[6], uint8_t key[16])
{ assert(dev[0] == 2 && dev[5] == 7); memset(host, 3, 6); memset(key, 4, 16); return has_bond; }
bool transport_bt_take_native_wake_request(void)
{ bool pending = immediate_wake; immediate_wake = false; return pending; }
unsigned esp32_battery_percent(uint16_t mv) { return mv >= 3600 ? 25 : 5; }
uint16_t radio_probe(i2c_inst_t *b, uint8_t addr, bool (*valid)(void), unsigned mode)
{ assert(b == i2c1 && addr == RADIO_ADDR && valid() && mode == RADIO_PROBE_BATTERY); return ++battery_samples == 1 ? sample_mv : wake_mv; }
bool radio_probe_ns2_wake(i2c_inst_t *b, uint8_t addr, bool (*valid)(void),
                          const uint8_t own[6], const uint8_t host[6], radio_wake_result_t *result)
{ assert(b == i2c1 && addr == RADIO_ADDR && valid() && own[5] == 7 && host[0] == 3); wake_attempts++; result->power_interrupted = false; result->radio_identity_matches = wake_ok; return wake_ok; }
void boot_set_memory(boot_memory_s *b) { next_boot = *b; boot_writes++; }
void sys_hal_reboot(void) { longjmp(reboot_jump, 1); }
void tight_loop_contents(void) { assert(false); }

static void reset_case(void)
{
    now_ms = 0; home_at = home_until = power_at = usb_at = UINT32_MAX;
    has_bond = wake_ok = true; pmic_error = immediate_wake = false; sample_mv = wake_mv = 4200;
    selected_host_allowed = true;
    memset(gamepad.host_mac_switch, 3, sizeof(gamepad.host_mac_switch));
    memset(switchpair.link_key, 4, sizeof(switchpair.link_key));
    battery_samples = wake_attempts = boot_writes = 0;
    memset(&next_boot, 0, sizeof(next_boot));
}

int main(void)
{
    reset_case();
    has_bond = false;
    assert(!cb_hoja_standby() && !battery_samples && !wake_attempts);

    reset_case();
    gamepad.host_mac_switch[0] = 9; // Manufacturer pairing changed after admission.
    assert(!cb_hoja_standby() && !battery_samples && !wake_attempts);

    reset_case();
    selected_host_allowed = false; // Manual route no longer targets this bond.
    assert(!cb_hoja_standby() && !battery_samples && !wake_attempts);

    reset_case();
    sample_mv = 3200;
    assert(!cb_hoja_standby() && battery_samples == 1 && !wake_attempts);

    reset_case();
    wake_mv = 3500; // Battery falls below reserve at the five-minute refresh.
    assert(!cb_hoja_standby() && battery_samples == 2 &&
           !wake_attempts && now_ms >= BATTERY_REFRESH_MS);

    reset_case();
    power_at = 650;
    assert(!cb_hoja_standby() && !wake_attempts && !boot_writes);

    reset_case();
    home_at = 650; home_until = 720;
    assert(setjmp(reboot_jump) == 0 ? (cb_hoja_standby(), false) : true);
    assert(wake_attempts == 1 && boot_writes == 1 && battery_samples == 2);
    assert(next_boot.report_format == CORE_REPORTFORMAT_SWPRO &&
           next_boot.gamepad_method == GAMEPAD_METHOD_BLUETOOTH && next_boot.mode_chosen);

    reset_case();
    immediate_wake = true; // HOME was tapped during the Classic reconnect grace.
    assert(setjmp(reboot_jump) == 0 ? (cb_hoja_standby(), false) : true);
    assert(wake_attempts == 1 && boot_writes == 1 && battery_samples == 2 && !immediate_wake);

    reset_case();
    home_at = 650; home_until = 720; wake_mv = 3500;
    assert(!cb_hoja_standby() && battery_samples == 2 &&
           !wake_attempts && !boot_writes);

    reset_case();
    home_at = 650; home_until = 720; wake_mv = 0; // Radio/ADC failed after admission.
    assert(!cb_hoja_standby() && battery_samples == 2 &&
           !wake_attempts && !boot_writes);

    reset_case();
    home_at = 650; home_until = 720; power_at = 900;
    assert(!cb_hoja_standby() && battery_samples == 1 &&
           !wake_attempts && !boot_writes); // Manual Power wins during sample.

    reset_case();
    home_at = 650; home_until = 720; usb_at = 900;
    assert(setjmp(reboot_jump) == 0 ? (cb_hoja_standby(), false) : true);
    assert(!wake_attempts && !boot_writes); // Charger arrival resumes normal firmware.

    reset_case();
    usb_at = 650;
    assert(setjmp(reboot_jump) == 0 ? (cb_hoja_standby(), false) : true);
    assert(!wake_attempts && !boot_writes);

    reset_case();
    usb_at = 300; // Cable arrives while the initial bridge sample is starting.
    assert(setjmp(reboot_jump) == 0 ? (cb_hoja_standby(), false) : true);
    assert(!wake_attempts && !boot_writes);

    reset_case();
    home_at = 650; home_until = 720; power_at = 2500; wake_ok = false;
    assert(!cb_hoja_standby() && wake_attempts == 1 && !boot_writes);

    reset_case();
    pmic_error = true;
    assert(!cb_hoja_standby() && !wake_attempts);

    puts("native wake production standby fault paths passed");
    return 0;
}
