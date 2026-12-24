#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "board_config.h"
#include "drivers/bluetooth/esp32_battery.h"
#include "hardware/clocks.h"
#include "hardware/flash.h"
#include "hardware/i2c.h"
#include "hardware/watchdog.h"
#include "pico/stdio_usb.h"
#include "pico/stdlib.h"
#include "identity.h"
#include "main.h"
#include "radio_probe.h"
#include "standby.h"

enum {
    PMIC_ADDRESS = 0x6a,
    RADIO_ADDRESS = 0x76,
    MIN_PERCENT = 20,
    HOST_INPUT_MS = 30000,
    UNPLUG_MS = 30000,
    HOME_MS = 60000,
    REPORT_MS = 60000,
};

static uint8_t own_mac[6];
static uint8_t host_mac[6];
static radio_wake_result_t wake_result;
static uint16_t preflight_mv;
static uint16_t home_mv;
static const char *reason = "not-started";
static bool usb_initialized;
static bool wired_control;

static void init_bus(void)
{
    i2c_init(i2c1, 100000);
    gpio_set_function(22, GPIO_FUNC_I2C);
    gpio_set_function(23, GPIO_FUNC_I2C);
}

static standby_source_t power_source(void)
{
    uint8_t reg = 0;
    uint8_t status = 0;
    int written = i2c_write_timeout_us(i2c1, PMIC_ADDRESS, &reg, 1, true, 2000);
    int read = written == 1 ? i2c_read_timeout_us(i2c1, PMIC_ADDRESS, &status, 1, false, 2000) : -1;
    return standby_source(read == 1, status);
}

static bool usb_power_valid(void)
{
    return gpio_get(PGPIO_BUTTON_MODE) && power_source() == STANDBY_SOURCE_USB;
}

static bool battery_power_valid(void)
{
    return gpio_get(PGPIO_BUTTON_MODE) && power_source() == STANDBY_SOURCE_BATTERY;
}

static uint16_t battery_sample(bool (*source_valid)(void))
{
    if (!source_valid())
        return 0;
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);
    for (unsigned i = 0; i < 6; ++i)
    {
        sleep_ms(100);
        watchdog_update();
        if (!source_valid())
            break;
    }
    uint16_t mv = source_valid() ? radio_probe(i2c1, RADIO_ADDRESS, source_valid,
                                               RADIO_PROBE_BATTERY) : 0;
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
    init_bus();
    return source_valid() ? mv : 0;
}

static bool sufficient_charge(uint16_t mv)
{
    return mv >= 3000 && mv <= 4400 && esp32_battery_percent(mv) >= MIN_PERCENT;
}

static int hex_digit(int c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static bool read_host_address(void)
{
    absolute_time_t deadline = make_timeout_time_ms(HOST_INPUT_MS);
    for (unsigned digit = 0; digit < 12;)
    {
        if (time_reached(deadline) || !usb_power_valid())
            return false;
        int c = getchar_timeout_us(0);
        if (c < 0)
        {
            watchdog_update();
            sleep_ms(5);
            continue;
        }
        int value = hex_digit(c);
        if (value < 0)
            return false;
        unsigned byte = digit / 2;
        host_mac[byte] = (uint8_t)((host_mac[byte] << 4) | value);
        ++digit;
    }
    const uint8_t blank[6] = {0};
    const uint8_t erased[6] = {0xff, 0xff, 0xff, 0xff, 0xff, 0xff};
    return memcmp(host_mac, blank, 6) && memcmp(host_mac, erased, 6) &&
           memcmp(host_mac, own_mac, 6);
}

static bool wait_for_battery(void)
{
    absolute_time_t deadline = make_timeout_time_ms(UNPLUG_MS);
    while (!time_reached(deadline))
    {
        int command = getchar_timeout_us(0);
        if (command == 'q')
        {
            reason = "mac-only";
            return false;
        }
        if (command == 'w')
        {
            wired_control = true;
            return true;
        }
        if (!gpio_get(PGPIO_BUTTON_MODE))
        {
            reason = "manual-power";
            return false;
        }
        standby_source_t source = power_source();
        if (source == STANDBY_SOURCE_BATTERY)
            return true;
        if (source != STANDBY_SOURCE_USB)
        {
            reason = "power-source-unknown";
            return false;
        }
        watchdog_update();
        sleep_ms(50);
    }
    reason = "unplug-timeout";
    return false;
}

static bool wait_for_home_edge(void)
{
    bool previous = !gpio_get(PGPIO_PUSH_I);
    absolute_time_t deadline = make_timeout_time_ms(HOME_MS);
    absolute_time_t next_power = get_absolute_time();
    while (!time_reached(deadline))
    {
        if (!gpio_get(PGPIO_BUTTON_MODE))
        {
            reason = "manual-power";
            return false;
        }
        if (time_reached(next_power))
        {
            if (!battery_power_valid())
            {
                reason = "battery-source-lost";
                return false;
            }
            next_power = make_timeout_time_ms(100);
        }
        bool home = !gpio_get(PGPIO_PUSH_I);
        if (home && !previous)
            return true;
        previous = home;
        watchdog_update();
        sleep_ms(10);
    }
    reason = "home-timeout";
    return false;
}

static void report_until_return(void)
{
    absolute_time_t deadline = make_timeout_time_ms(REPORT_MS);
    while (!time_reached(deadline))
    {
        if (power_source() == STANDBY_SOURCE_USB && stdio_usb_connected())
        {
            printf("GCU-WAKE reason=%s preflight_mv=%u home_mv=%u start=%d own=%d params=%d data=%d enable=%d interrupted=%d connected=%d connection_status=%d interval_us=%u disconnect=0x%02x events=%u frames=%u\n",
                   reason, (unsigned)preflight_mv, (unsigned)home_mv,
                   wake_result.radio_start_status, wake_result.radio_identity_matches,
                   wake_result.advertising_parameters_status,
                   wake_result.advertising_data_status, wake_result.advertising_enable_status,
                   wake_result.power_interrupted,
                   wake_result.connected, wake_result.connection_status,
                   (unsigned)wake_result.connection_interval_units * 1250,
                   (unsigned)wake_result.disconnect_reason, wake_result.hci_events,
                   wake_result.good_frames);
            stdio_flush();
            if (getchar_timeout_us(0) == 'q')
                break;
        }
        watchdog_update();
        sleep_ms(100);
    }
}

int main(void)
{
    watchdog_enable(3000, false);
    wake_result.radio_start_status = -1;
    wake_result.advertising_parameters_status = -1;
    wake_result.advertising_data_status = -1;
    wake_result.advertising_enable_status = -1;
    wake_result.connection_status = -1;
    gpio_init(BLUETOOTH_DRIVER_ENABLE_PIN);
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT); // Hold ESP32 EN low until checked.
    gpio_init(PGPIO_SCAN_C);
    gpio_set_dir(PGPIO_SCAN_C, GPIO_OUT); // Only the HOME matrix row is active.
    gpio_init(PGPIO_PUSH_I);
    gpio_pull_up(PGPIO_PUSH_I);
    gpio_init(PGPIO_BUTTON_MODE);
    gpio_pull_up(PGPIO_BUTTON_MODE);
    set_sys_clock_48mhz();
    clock_stop(clk_adc);
    clock_stop(clk_rtc);
    init_bus();
    flash_start_xip(); // Read-only settings lookup after a BOOTSEL SRAM load.
    if (!gcu_ram_ns2_identity((const uint8_t *)XIP_BASE, 0x100000u, own_mac))
    {
        reason = "identity-invalid";
        goto finish;
    }
    if (!stdio_usb_init())
    {
        reason = "usb-init";
        goto finish;
    }
    usb_initialized = true;
    absolute_time_t usb_deadline = make_timeout_time_ms(5000);
    while (!stdio_usb_connected() && !time_reached(usb_deadline))
    {
        watchdog_update();
        sleep_ms(20);
    }
    if (!stdio_usb_connected() || !usb_power_valid())
    {
        reason = "usb-not-ready";
        goto finish;
    }
    preflight_mv = battery_sample(usb_power_valid);
    if (!sufficient_charge(preflight_mv))
    {
        reason = "battery-low";
        goto finish;
    }
    puts("GCU-WAKE host-address-requested");
    stdio_flush();
    if (!read_host_address())
    {
        reason = "host-address-invalid";
        goto finish;
    }
    printf("GCU-WAKE ready preflight_mv=%u\n", (unsigned)preflight_mv);
    stdio_flush();
    if (!wait_for_battery() || (!wired_control && !wait_for_home_edge()))
        goto finish;
    bool (*source_valid)(void) = wired_control ? usb_power_valid : battery_power_valid;
    home_mv = battery_sample(source_valid);
    if (!sufficient_charge(home_mv))
    {
        reason = "battery-low-after-home";
        goto finish;
    }
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);
    for (unsigned i = 0; i < 6; ++i)
    {
        sleep_ms(100);
        watchdog_update();
        if (!source_valid())
        {
            reason = "battery-source-lost";
            goto finish;
        }
    }
    (void)radio_probe_ns2_wake(i2c1, RADIO_ADDRESS, source_valid,
                               own_mac, host_mac, &wake_result);
    reason = wake_result.power_interrupted ? "radio-power-changed" :
             wake_result.advertising_enable_status == 0 ?
                 (wired_control ? "advertised-wired" : "advertised") : "radio-setup-failed";
finish:
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
    init_bus();
    if (usb_initialized)
        report_until_return();
    watchdog_reboot(0, 0, 0);
    while (true) tight_loop_contents();
}
