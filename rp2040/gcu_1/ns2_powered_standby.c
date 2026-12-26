// GCU-R4K opt-in powered standby. This runs after the normal application has
// stopped its tasks and put the ESP32 bridge in reset. The wake exchange uses
// the same direct HLINK/HCI path that passed the closed-shell SRAM trial.
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#if defined(GCU_STANDBY_HOST_TEST)
#include "native_wake_host_shim.h"
#else
#include "main.h"
#include "board_config.h"
#include "drivers/bluetooth/esp32_battery.h"
#include "hardware/clocks.h"
#include "hardware/i2c.h"
#include "hardware/watchdog.h"
#include "hal/sys_hal.h"
#include "pico/stdlib.h"
#include "radio_probe.h"
#include "transport/transport.h"
#include "transport/transport_bt.h"
#include "utilities/boot.h"
#include "utilities/console_hosts.h"
#include "utilities/ns2_pairing_store.h"
#include "utilities/settings.h"
#endif

enum {
    PMIC_ADDR = 0x6a,
    RADIO_ADDR = 0x76,
    BATTERY_REFRESH_MS = 300000,
    POWER_CHECK_MS = 100,
    MIN_STANDBY_SOC = 20,
};

static void standby_i2c_init(void)
{
    i2c_init(i2c1, 100000);
    gpio_set_function(22, GPIO_FUNC_I2C);
    gpio_set_function(23, GPIO_FUNC_I2C);
}

// STAT0 bit zero is VIN power present. An I2C error is unknown, not battery.
static int standby_power_source(void)
{
    const uint8_t reg = 0;
    uint8_t status = 0;
    int w = i2c_write_timeout_us(i2c1, PMIC_ADDR, &reg, 1, true, 2000);
    int r = w == 1 ? i2c_read_timeout_us(i2c1, PMIC_ADDR, &status, 1, false, 2000) : -1;
    return r == 1 ? ((status & 1u) ? 1 : 0) : -1;
}

static bool standby_battery_power(void)
{
    return gpio_get(PGPIO_BUTTON_MODE) && standby_power_source() == 0;
}

static void standby_radio_hold(void)
{
    gpio_put(BLUETOOTH_DRIVER_ENABLE_PIN, false);
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
    standby_i2c_init();
}

static bool standby_radio_release(void)
{
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);
    for (unsigned i = 0; i < 6; ++i)
    {
        sleep_ms(100);
        watchdog_update();
        if (!standby_battery_power())
        {
            standby_radio_hold();
            return false;
        }
    }
    return true;
}

static uint16_t standby_battery_sample(void)
{
    if (!standby_radio_release())
        return 0;
    uint16_t mv = radio_probe(i2c1, RADIO_ADDR, standby_battery_power, RADIO_PROBE_BATTERY);
    standby_radio_hold();
    return mv;
}

static bool standby_charge_ok(uint16_t mv)
{
    return mv >= 3000 && mv <= 4400 &&
           esp32_battery_percent(mv) >= MIN_STANDBY_SOC;
}

static bool standby_voltage_safe(uint16_t mv)
{
    if (standby_charge_ok(mv))
        return true;
    if (standby_power_source() == 1)
        sys_hal_reboot();
    return false;
}

static void standby_resume_classic(void)
{
    // The one-shot boot memory forces the already paired Classic Switch mode
    // after wake, independent of the owner's default mode or button timing.
    boot_memory_s next = {0};
    next.report_format = CORE_REPORTFORMAT_SWPRO;
    next.gamepad_method = GAMEPAD_METHOD_BLUETOOTH;
    next.mode_chosen = 1;
    boot_set_memory(&next);
    sys_hal_reboot();
    while (true)
        tight_loop_contents();
}

bool cb_hoja_standby(void)
{
    uint8_t own_mac[6], host_mac[6], key[16];
    transport_mode_mac(own_mac, CORE_REPORTFORMAT_SLIPPI);
    bool enrolled = ns2_pairing_store_load(own_mac, host_mac, key);
    memset(key, 0, sizeof(key));
    // Recheck at the board handoff. A manufacturer re-pair or a manual host
    // change after the transport requested standby must not wake an old host.
    if (!enrolled || !gamepad_config || !switchpair_config ||
        memcmp(host_mac, gamepad_config->host_mac_switch, sizeof(host_mac)) != 0)
        return false;
#if defined(HOJA_GCU_R4K_HOST_MANUAL) && HOJA_GCU_R4K_HOST_MANUAL
    console_hosts_s hosts;
    const console_hosts_s *saved = console_hosts_load(&hosts) ? &hosts : NULL;
#else
    const console_hosts_s *saved = NULL;
#endif
    if (!console_hosts_legacy_wake_allowed(saved, gamepad_config->host_mac_switch,
                                           switchpair_config->link_key, NULL, NULL))
        return false;

    // USB is absent in this path. Keep the radio off between voltage samples;
    // RP2040 and the charger remain powered so HOME is electrically detectable.
    set_sys_clock_48mhz();
    clock_stop(clk_adc);
    clock_stop(clk_rtc);
    standby_i2c_init();
    standby_radio_hold();
    gpio_put(PGPIO_SCAN_C, false);
    bool prior_home = !gpio_get(PGPIO_PUSH_I);
    if (standby_power_source() != 0)
    {
        if (standby_power_source() == 1)
            sys_hal_reboot(); // Charging or cable arrival: resume ordinary firmware.
        return false;
    }
    uint16_t mv = standby_battery_sample();
    if (!standby_voltage_safe(mv))
        return false;
    bool immediate_home = transport_bt_take_native_wake_request();

    absolute_time_t next_power = make_timeout_time_ms(POWER_CHECK_MS);
    absolute_time_t next_voltage = make_timeout_time_ms(BATTERY_REFRESH_MS);
    unsigned power_errors = 0;
    for (;;)
    {
        watchdog_update();
        if (!gpio_get(PGPIO_BUTTON_MODE))
            return false; // Manual Power retains the existing ship-mode path.
        if (time_reached(next_power))
        {
            int source = standby_power_source();
            if (source == 1)
                sys_hal_reboot();
            if (source < 0)
            {
                if (++power_errors >= 3)
                    return false;
            }
            else
                power_errors = 0;
            next_power = make_timeout_time_ms(POWER_CHECK_MS);
        }
        if (time_reached(next_voltage))
        {
            mv = standby_battery_sample();
            if (!standby_voltage_safe(mv))
                return false;
            next_voltage = make_timeout_time_ms(BATTERY_REFRESH_MS);
        }

        bool home = !gpio_get(PGPIO_PUSH_I);
        bool requested = immediate_home;
        immediate_home = false;
        if (requested || (home && !prior_home))
        {
            sleep_ms(10); // Discard contact bounce and short glitches.
            watchdog_update();
            if ((requested || !gpio_get(PGPIO_PUSH_I)) && standby_battery_power())
            {
                // The periodic sample may be nearly five minutes old. Do not
                // run a wake radio exchange using that stale safety decision.
                mv = standby_battery_sample();
                next_voltage = make_timeout_time_ms(BATTERY_REFRESH_MS);
                if (!standby_voltage_safe(mv))
                    return false;
                if (!standby_radio_release())
                {
                    if (standby_power_source() == 1)
                        sys_hal_reboot();
                    return false;
                }
                radio_wake_result_t result;
                bool advertised = radio_probe_ns2_wake(i2c1, RADIO_ADDR,
                    standby_battery_power, own_mac, host_mac, &result);
                standby_radio_hold();
                if (advertised && !result.power_interrupted &&
                    result.radio_identity_matches)
                    standby_resume_classic();
                // A failed radio exchange leaves the bond intact. Wait for a
                // fresh HOME edge, with the bridge again held in reset.
            }
        }
        prior_home = home;
        sleep_ms(10);
    }
}
