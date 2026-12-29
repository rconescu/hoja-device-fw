// Battery-powered Switch startup: briefly transmit this GCU's enrolled native
// wake advertisement, then restart the bridge for its saved Classic gameplay
// connection. Ordinary sleep uses the existing PMIC ship-mode shutdown.
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#if defined(HOJA_GCU_R4K_GRIP_TRACE) && HOJA_GCU_R4K_GRIP_TRACE
#include "grip_trace.h"
#define WAKE_NOTE(stage, status) gcu_grip_trace_note(GCU_GRIP_TRACE_WAKE_STAGE, (stage), (status))
#else
#define WAKE_NOTE(stage, status) ((void)0)
#endif

#if defined(GCU_POWERON_HOST_TEST)
#include "poweron_wake_host_shim.h"
#else
#include "main.h"
#include "board_config.h"
#include "devices/battery.h"
#include "drivers/bluetooth/esp32_battery.h"
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
#include "devices/rgb.h"
#include "input/mapper.h"
#endif
#include "hardware/i2c.h"
#include "hardware/watchdog.h"
#include "pico/stdlib.h"
#include "radio_probe.h"
#include "transport/transport.h"
#include "transport/transport_bt.h"
#include "utilities/boot.h"
#include "utilities/ns2_pairing_store.h"
#include "utilities/settings.h"
#if defined(HOJA_GCU_R4K_HOST_MANUAL) && HOJA_GCU_R4K_HOST_MANUAL
#include "utilities/console_hosts.h"
#endif
#endif

enum { PMIC_ADDR = 0x6a, RADIO_ADDR = 0x76, MIN_WAKE_SOC = 20 };

#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
static uint32_t last_rgb_tick_us;

void gcu_poweron_wake_rgb_tick(void)
{
    uint32_t now = time_us_32();
    if ((uint32_t)(now - last_rgb_tick_us) >= RGB_TASK_INTERVAL)
    {
        last_rgb_tick_us = now;
        rgb_task(now);
    }
}

// Yellow means the bridge accepted advertising enable. White remains the
// ordinary Classic reconnect cue after this bounded wake attempt.
void gcu_poweron_wake_advertising_started(void)
{
    rgb_set_pulsing(COLOR_YELLOW);
    last_rgb_tick_us = time_us_32() - RGB_TASK_INTERVAL;
    gcu_poweron_wake_rgb_tick();
}
#endif

static int power_source(void)
{
    const uint8_t reg = 0;
    uint8_t status = 0;
    i2c_init(i2c1, 100000);
    int w = i2c_write_timeout_us(i2c1, PMIC_ADDR, &reg, 1, true, 2000);
    int r = w == 1 ? i2c_read_timeout_us(i2c1, PMIC_ADDR, &status, 1, false, 2000) : -1;
    return r == 1 ? ((status & 1u) ? 1 : 0) : -1;
}

static bool battery_only(void)
{
    return power_source() == 0;
}

static void radio_hold(void)
{
    gpio_put(BLUETOOTH_DRIVER_ENABLE_PIN, false);
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
}

static bool radio_release(void)
{
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);
    for (unsigned i = 0; i < 6; ++i)
    {
        sleep_ms(100);
        watchdog_update();
        if (!battery_only())
        {
            radio_hold();
            return false;
        }
    }
    return true;
}

void cb_hoja_poweron_wake(void)
{
    const boot_info_s *boot = boot_get_info();
    // A saved Switch Bluetooth default is eligible even if the one-time A
    // sample was missed. USB, pairing, recovery and other modes remain gated.
    if (!boot || boot->reportformat != CORE_REPORTFORMAT_SWPRO ||
        boot->transport != GAMEPAD_TRANSPORT_BLUETOOTH ||
        boot->pairing || boot->flags)
    {
        WAKE_NOTE(GCU_WAKE_TRACE_MODE, 0);
        return;
    }

    battery_status_s power = {0};
    battery_get_status(&power);
    // The charger can pass initialization yet miss its first 1 ms status
    // read. Retry only that transient case; a failed charger initialization
    // still skips native wake. The independent PMIC and voltage checks below
    // continue to fail closed on external power or low battery.
    if (!power.connected && battery_init_complete())
    {
        for (unsigned attempt = 0; attempt < 3 && !power.connected; ++attempt)
        {
            sleep_ms(10);
            watchdog_update();
            (void)battery_peek_status(&power);
        }
    }
    if (!power.connected || power.plugged)
    {
        WAKE_NOTE(GCU_WAKE_TRACE_POWER_SNAPSHOT, power.plugged ? 1 : 0);
        return;
    }
    if (!transport_bt_host_paired(CORE_REPORTFORMAT_SWPRO))
    {
        WAKE_NOTE(GCU_WAKE_TRACE_CLASSIC_BOND, 0);
        return;
    }

    uint8_t own_mac[6], host_mac[6], key[16];
    transport_mode_mac(own_mac, CORE_REPORTFORMAT_SLIPPI);
    bool enrolled = ns2_pairing_store_load(own_mac, host_mac, key);
    memset(key, 0, sizeof(key));
    // The Classic pairing slot can be replaced by a Switch 1. The native
    // record belongs to the Switch 2 enrolled over USB; only wake that host
    // when both saved host addresses agree. Unknown hosts use Classic only.
    if (!enrolled || !gamepad_config ||
        memcmp(host_mac, gamepad_config->host_mac_switch, sizeof(host_mac)) != 0)
    {
        WAKE_NOTE(GCU_WAKE_TRACE_NATIVE_BOND, 0);
        return;
    }
    if (!battery_only())
    {
        WAKE_NOTE(GCU_WAKE_TRACE_PMIC_SOURCE, 0);
        return;
    }

#if defined(HOJA_GCU_R4K_HOST_MANUAL) && HOJA_GCU_R4K_HOST_MANUAL
    console_hosts_s hosts;
    const console_hosts_s *saved = console_hosts_load(&hosts) ? &hosts : NULL;
    if (!switchpair_config ||
        !console_hosts_legacy_wake_allowed(saved, gamepad_config->host_mac_switch,
                                           switchpair_config->link_key, NULL, NULL))
    {
        WAKE_NOTE(GCU_WAKE_TRACE_HOST_CHOICE, 0);
        return; // Manual and confirmed automatic preferences share one guard.
    }
#endif

#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    bool early_rgb_started = false;
#endif

    // The bridge boots once for an unsmoothed battery reading with its
    // controller stopped, then again for the bounded native wake exchange.
    // Failed checks skip the wake attempt and still permit Classic gameplay.
    radio_hold();
    if (!radio_release()) {
        WAKE_NOTE(GCU_WAKE_TRACE_BATTERY_RELEASE_POWER, 0);
        goto done;
    }
    uint16_t mv = radio_probe(i2c1, RADIO_ADDR, battery_only, RADIO_PROBE_BATTERY);
    radio_hold();
    if (mv < 3000 || mv > 4400 || esp32_battery_percent(mv) < MIN_WAKE_SOC) {
        WAKE_NOTE(GCU_WAKE_TRACE_BATTERY_RESERVE, mv);
        goto done;
    }
    if (!radio_release()) {
        WAKE_NOTE(GCU_WAKE_TRACE_WAKE_RELEASE_POWER, 0);
        goto done;
    }

#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    // The boot hook still owns the radio. Start only local mapping and RGB so
    // the controller visibly starts while the wake beacon is on the air.
    mapper_init();
    rgb_init(-1, -1);
    rgb_set_pulsing(COLOR_WHITE);
    early_rgb_started = true;
    last_rgb_tick_us = time_us_32() - RGB_TASK_INTERVAL;
    gcu_poweron_wake_rgb_tick();
#endif

    radio_wake_result_t result = {
        .radio_start_status = -1,
        .advertising_parameters_status = -1,
        .advertising_data_status = -1,
        .advertising_enable_status = -1,
    };
    (void)radio_probe_ns2_wake(i2c1, RADIO_ADDR, battery_only, own_mac, host_mac, &result);
    if (result.advertising_enable_status == 0)
        WAKE_NOTE(GCU_WAKE_TRACE_ADV_STARTED, result.power_interrupted ? 1 : 0);
    else if (result.radio_start_status != 0)
        WAKE_NOTE(GCU_WAKE_TRACE_RADIO_START, (uint16_t)result.radio_start_status);
    else if (!result.radio_identity_matches)
        WAKE_NOTE(GCU_WAKE_TRACE_HCI_IDENTITY_UNCONFIRMED, 0);
    else if (result.advertising_parameters_status != 0)
        WAKE_NOTE(GCU_WAKE_TRACE_ADV_PARAMETERS, (uint16_t)result.advertising_parameters_status);
    else if (result.advertising_data_status != 0)
        WAKE_NOTE(GCU_WAKE_TRACE_ADV_DATA, (uint16_t)result.advertising_data_status);
    else
        WAKE_NOTE(GCU_WAKE_TRACE_ADV_ENABLE, (uint16_t)result.advertising_enable_status);
done:
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    if (early_rgb_started)
        rgb_clear_pulsing();
#endif
    // The subsequent normal FLOSS startup must own a fresh bridge session and
    // the board-configured 400 kHz PMIC bus, regardless of diagnostic outcome.
    radio_hold();
    i2c_init(i2c1, 400000);
}
