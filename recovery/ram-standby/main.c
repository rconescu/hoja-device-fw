#include <stdio.h>
#include "board_config.h"
#include "main.h"
#include "standby.h"
#include "hardware/clocks.h"
#include "hardware/i2c.h"
#include "hardware/pll.h"
#include "hardware/regs/i2c.h"
#include "hardware/watchdog.h"
#include "pico/runtime_init.h"
#include "pico/sem.h"
#include "pico/stdio_usb.h"
#include "pico/stdlib.h"

#if GCU_STANDBY_HCI_PROBE || GCU_STANDBY_BATTERY_TRIAL
#include "radio_probe.h"
#endif
#if GCU_STANDBY_BATTERY_TRIAL
#include "drivers/bluetooth/esp32_battery.h"
#endif

// GCU-R4K has the PMIC and ESP32 on I2C1. Only read STATUS0 and send the
// ordinary volatile radio version request. No application or PMIC writes.
enum
{
    PMIC_ADDRESS = 0x6a,
    RADIO_ADDRESS = 0x76,
    VIN_POLL_MS = 100,
    RADIO_STOP_TIMEOUT_US = 2000,
};

typedef struct
{
    int write_count;
    int read_count;
    uint8_t status;
} vin_sample_t;

static void init_bus(void)
{
    i2c_init(i2c1, 100000);
    gpio_set_function(22, GPIO_FUNC_I2C);
    gpio_set_function(23, GPIO_FUNC_I2C);
}

static vin_sample_t vin_sample(void)
{
    uint8_t reg = 0;
    vin_sample_t sample = {0};
    sample.write_count = i2c_write_timeout_us(i2c1, PMIC_ADDRESS, &reg, 1, true, 2000);
    if (sample.write_count == 1)
        sample.read_count = i2c_read_timeout_us(i2c1, PMIC_ADDRESS, &sample.status, 1, false, 2000);
    return sample;
}

static standby_source_t read_power_source(void)
{
    vin_sample_t sample = vin_sample();
    return standby_source(sample.read_count == 1, sample.status);
}

static bool vin_good(void) { return read_power_source() == STANDBY_SOURCE_USB; }

#if GCU_STANDBY_USB_TRACE
static void trace_power(const char *stage, vin_sample_t sample)
{
    printf("GCU-STANDBY %s vin_write=%d vin_read=%d status=0x%02x en=%d\n",
           stage, sample.write_count, sample.read_count, sample.status,
           gpio_get(BLUETOOTH_DRIVER_ENABLE_PIN));
    stdio_flush();
}
#endif

static void input_pullup(uint pin)
{
    gpio_init(pin);
    gpio_pull_up(pin);
}

#if !GCU_STANDBY_USB_TRACE
static void power_save_clocks(void)
{
    // Keep CLK_REF unchanged for the timer/watchdog. The host console starts
    // after this trial, so USB/ADC/RTC and both PLLs can be stopped here.
    clock_configure_undivided(clk_sys, CLOCKS_CLK_SYS_CTRL_SRC_VALUE_CLK_REF, 0, XOSC_HZ);
    clock_configure_undivided(clk_peri, 0, CLOCKS_CLK_PERI_CTRL_AUXSRC_VALUE_CLK_SYS, XOSC_HZ);
    clock_stop(clk_adc);
    clock_stop(clk_usb);
    clock_stop(clk_rtc);
    pll_deinit(pll_sys);
    pll_deinit(pll_usb);
}
#endif

#if GCU_STANDBY_GPIO_WAKE
static semaphore_t standby_wake;

static void standby_gpio_edge(uint gpio, uint32_t events)
{
    if ((gpio == PGPIO_PUSH_I || gpio == PGPIO_BUTTON_MODE) && events & GPIO_IRQ_EDGE_FALL)
        sem_release(&standby_wake);
}

static void standby_set_gpio_wake(bool enabled)
{
    if (enabled)
    {
        sem_init(&standby_wake, 0, 1);
        gpio_set_irq_enabled_with_callback(PGPIO_PUSH_I, GPIO_IRQ_EDGE_FALL, true, standby_gpio_edge);
    }
    else
        gpio_set_irq_enabled(PGPIO_PUSH_I, GPIO_IRQ_EDGE_FALL, false);
    gpio_set_irq_enabled(PGPIO_BUTTON_MODE, GPIO_IRQ_EDGE_FALL, enabled);
}
#endif

static standby_result_t wait_for_home(uint32_t *elapsed, uint32_t limit_ms, standby_source_t source)
{
    bool source_valid = false;
    bool previous_home = false;
    uint32_t next_vin = 0;
    const uint32_t start = to_ms_since_boot(get_absolute_time());
    bool first = true;
    standby_result_t result;
#if GCU_STANDBY_GPIO_WAKE
    standby_set_gpio_wake(true);
#endif
    while (true)
    {
        *elapsed = first ? 0 : to_ms_since_boot(get_absolute_time()) - start;
        bool power = !gpio_get(PGPIO_BUTTON_MODE);
        bool home = !gpio_get(PGPIO_PUSH_I);
        if (*elapsed >= next_vin || home || power)
        {
            source_valid = read_power_source() == source;
            next_vin = *elapsed + VIN_POLL_MS;
        }
        result = standby_sample(*elapsed, source_valid, power, home, previous_home);
        if (result != STANDBY_WAIT)
            break;
        if (*elapsed >= limit_ms)
        {
            result = STANDBY_TIMEOUT;
            break;
        }
        first = false;
        previous_home = home;
        watchdog_update();
#if GCU_STANDBY_GPIO_WAKE
        if (!home)
        {
            uint32_t wake_at = next_vin < limit_ms ? next_vin : limit_ms;
            sem_acquire_timeout_ms(&standby_wake, wake_at - *elapsed);
            continue;
        }
#endif
        sleep_ms(STANDBY_SAMPLE_MS);
    }
#if GCU_STANDBY_GPIO_WAKE
    standby_set_gpio_wake(false);
#endif
    return result;
}

static uint16_t radio_version(absolute_time_t deadline)
{
#if GCU_STANDBY_USB_TRACE
    trace_power("radio-before-enable", vin_sample());
#endif
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);
#if GCU_STANDBY_USB_TRACE
    puts("GCU-STANDBY radio-enable-released");
    stdio_flush();
#endif
    sleep_ms(600);
#if GCU_STANDBY_USB_TRACE
    trace_power("radio-settled", vin_sample());
#endif
    const uint8_t request[32] = {0xfd};
    uint8_t reply[24];
    for (int retry = 0; retry < 40 && !time_reached(deadline); ++retry)
    {
        if (i2c_write_timeout_us(i2c1, RADIO_ADDRESS, request, sizeof(request), false, 10000) == sizeof(request))
        {
            sleep_ms(4);
            if (i2c_read_timeout_us(i2c1, RADIO_ADDRESS, reply, sizeof(reply), false, 10000) == sizeof(reply))
            {
                // The SDK read can return as soon as RX contains the last byte.
                // Finish the STOP before holding the target in reset or using the PMIC.
                i2c_hw_t *hw = i2c_get_hw(i2c1);
                absolute_time_t stop_deadline = make_timeout_time_us(RADIO_STOP_TIMEOUT_US);
                while (hw->status & I2C_IC_STATUS_MST_ACTIVITY_BITS)
                {
                    if (time_reached(stop_deadline))
                        return 0;
                    tight_loop_contents();
                }
                (void)hw->clr_stop_det;
                uint16_t version = (reply[1] << 8) | reply[2];
                if (version != 0 && version != 0xffff) return version;
            }
        }
        watchdog_update();
        sleep_ms(20);
    }
    return 0;
}

#if GCU_STANDBY_BATTERY_CYCLE
static void standby_battery_cycles(uint16_t version)
{
    enum { SAMPLE_COUNT = 3, OFF_INTERVAL_MS = 4000 };
    for (unsigned cycle = 1; cycle <= SAMPLE_COUNT; ++cycle)
    {
        if (version != 0xb005)
            return;
        init_bus();
        uint16_t mv = radio_probe(i2c1, RADIO_ADDRESS, vin_good, RADIO_PROBE_BATTERY);
        gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
        init_bus();
        printf("GCU-HCI standby_cycle=%u sample_mv=%u\n", cycle, (unsigned)mv);
        if (!mv || cycle == SAMPLE_COUNT)
            return;

        gpio_set_dir(PGPIO_SCAN_C, GPIO_OUT);
        uint32_t elapsed;
        standby_result_t result = wait_for_home(&elapsed, OFF_INTERVAL_MS, STANDBY_SOURCE_USB);
        gpio_set_dir(PGPIO_SCAN_C, GPIO_IN);
        if (result != STANDBY_TIMEOUT)
            return;
        version = radio_version(make_timeout_time_ms(3000));
    }
}
#endif

#if GCU_STANDBY_USB_TRACE
static bool trace_wait_for_usb(void)
{
    if (!stdio_usb_init())
        return false;
    for (int i = 0; i < 160 && !stdio_usb_connected(); ++i)
    {
        watchdog_update();
        sleep_ms(25);
    }
    if (!stdio_usb_connected())
        return false;

    vin_sample_t sample = vin_sample();
    for (int i = 0; i < 4; ++i)
    {
        printf("GCU-STANDBY ready vin_write=%d vin_read=%d status=0x%02x sys_hz=%lu\n",
               sample.write_count, sample.read_count, sample.status,
               (unsigned long)clock_get_hz(clk_sys));
        watchdog_update();
        sleep_ms(50);
    }
    return true;
}
#endif

#if GCU_STANDBY_BATTERY_TRIAL
// The margin is a diagnostic admission gate. The installed firmware retains
// its 5% critical-shutdown policy and is responsible for PMIC ship mode.
enum {
    BATTERY_TRIAL_MIN_PERCENT = 20,
    BATTERY_TRIAL_SAMPLES = 2,
    BATTERY_TRIAL_QUIET_MS = 4000,
    BATTERY_TRIAL_FRESH_MS = 6000,
    BATTERY_TRIAL_UNPLUG_CUE_MS = 30000,
};

static standby_source_t battery_source;
static absolute_time_t battery_sample_deadline;

static bool battery_trial_source_valid(void)
{
    return !time_reached(battery_sample_deadline) && gpio_get(PGPIO_BUTTON_MODE) &&
           read_power_source() == battery_source;
}

static uint16_t battery_trial_sample(standby_source_t source, absolute_time_t deadline)
{
    battery_source = source;
    battery_sample_deadline = deadline;
    if (!battery_trial_source_valid())
        return 0;
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);
    // Let the bridge boot without enabling Bluetooth. During boot, check the
    // power switch and charger repeatedly and release the board on a change.
    uint16_t mv = 0;
    bool ready = true;
    for (unsigned i = 0; i < 6 && ready; ++i)
    {
        sleep_ms(100);
        ready = battery_trial_source_valid();
        watchdog_update();
    }
    if (ready)
        mv = radio_probe(i2c1, RADIO_ADDRESS, battery_trial_source_valid, RADIO_PROBE_BATTERY);
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
    init_bus();
    return battery_trial_source_valid() ? mv : 0;
}

static const char *battery_trial_refusal(uint16_t mv)
{
    if (mv < 3000 || mv > 4400)
        return "battery-no-sample";
    if (esp32_battery_percent(mv) < BATTERY_TRIAL_MIN_PERCENT)
        return "battery-low";
    return NULL;
}

static void battery_trial_report(const char *reason, standby_source_t source,
                                 uint16_t preflight_mv, const uint16_t samples[], uint16_t radio,
                                 absolute_time_t deadline)
{
    while (!time_reached(deadline))
    {
        standby_source_t actual = read_power_source();
        if (stdio_usb_connected() && actual == STANDBY_SOURCE_USB)
        {
            printf("GCU-STANDBY reason=%s source=%s preflight_mv=%u first_mv=%u second_mv=%u radio=0x%04x\n",
                   reason, source == STANDBY_SOURCE_BATTERY ? "battery" : "usb",
                   (unsigned)preflight_mv, (unsigned)samples[0], (unsigned)samples[1], (unsigned)radio);
            stdio_flush();
            if (getchar_timeout_us(0) == 'q')
                return;
        }
        else if (actual == STANDBY_SOURCE_UNKNOWN)
            return;
        watchdog_update();
        sleep_ms(100);
    }
}

static void standby_battery_trial(void)
{
    uint16_t samples[BATTERY_TRIAL_SAMPLES] = {0};
    uint16_t radio = 0;
    uint16_t preflight_mv = battery_trial_sample(STANDBY_SOURCE_USB, make_timeout_time_ms(3000));
    const char *reason = battery_trial_refusal(preflight_mv);
    if (reason)
    {
        battery_trial_report(reason, STANDBY_SOURCE_USB, preflight_mv, samples, radio,
                             make_timeout_time_ms(500));
        return;
    }
    printf("GCU-STANDBY battery-ready preflight_mv=%u\n", (unsigned)preflight_mv);
    stdio_flush();

    absolute_time_t deadline = make_timeout_time_ms(5000);
    int key = PICO_ERROR_TIMEOUT;
    while (!time_reached(deadline) && vin_good() && gpio_get(PGPIO_BUTTON_MODE))
    {
        key = getchar_timeout_us(50000);
        if (key == 'r' || key == 'b')
            break;
        watchdog_update();
    }
    standby_source_t source = key == 'b' ? STANDBY_SOURCE_BATTERY : STANDBY_SOURCE_USB;
    if (key == 'b')
    {
        puts("GCU-STANDBY battery-unplug-now");
        stdio_flush();
        deadline = make_timeout_time_ms(BATTERY_TRIAL_UNPLUG_CUE_MS);
        while (!time_reached(deadline) && vin_good() && gpio_get(PGPIO_BUTTON_MODE))
        {
            sleep_ms(50);
            watchdog_update();
        }
    }
    reason = key != 'r' && key != 'b' ? "battery-not-armed" : NULL;
    standby_source_t actual = read_power_source();
    if (!reason && actual != source)
        reason = actual == STANDBY_SOURCE_UNKNOWN ? "battery-bus" : "battery-source";

    absolute_time_t report_until = make_timeout_time_ms(500);
    for (unsigned cycle = 0; !reason && cycle < BATTERY_TRIAL_SAMPLES; ++cycle)
    {
        absolute_time_t sample_deadline = cycle == 0 ? make_timeout_time_ms(3000) : report_until;
        samples[cycle] = battery_trial_sample(source, sample_deadline);
        reason = battery_trial_refusal(samples[cycle]);
        if (reason)
        {
            report_until = make_timeout_time_ms(250);
            break;
        }
        report_until = make_timeout_time_ms(BATTERY_TRIAL_FRESH_MS);
        uint32_t elapsed;
        standby_result_t input = wait_for_home(&elapsed, BATTERY_TRIAL_QUIET_MS, source);
        switch (input)
        {
            case STANDBY_TIMEOUT:
                break;
            case STANDBY_HOME:
                radio = radio_version(report_until);
                gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
                init_bus();
                actual = read_power_source();
                if (actual != source)
                    reason = "battery-home-power-changed";
                else
                    reason = radio == 0xb005 ? "battery-home" : "battery-radio";
                break;
            case STANDBY_POWER:
                reason = "battery-power";
                report_until = make_timeout_time_ms(250);
                break;
            case STANDBY_HOME_HELD:
                reason = "battery-home-held";
                break;
            default:
                actual = read_power_source();
                reason = actual == STANDBY_SOURCE_USB && source == STANDBY_SOURCE_BATTERY
                    ? "battery-replug" : "battery-bus";
                if (actual != STANDBY_SOURCE_USB)
                    report_until = make_timeout_time_ms(250);
                break;
        }
    }
    // A battery failure or manual Power immediately hands control back to the
    // installed application. Keep results only while the last sample is fresh.
    battery_trial_report(reason ? reason : "battery-timeout", source, preflight_mv, samples, radio, report_until);
}
#endif

int main(void)
{
    // ESP32 EN is open-drain. GPIOs from other matrix rows are high-impedance
    // after the ROM boot. Only pull row C low, so no other keys share HOME.
    gpio_init(BLUETOOTH_DRIVER_ENABLE_PIN);
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
    gpio_init(PGPIO_SCAN_C);
    gpio_set_dir(PGPIO_SCAN_C, GPIO_OUT);
    input_pullup(PGPIO_PUSH_I);
    input_pullup(PGPIO_BUTTON_MODE);

    watchdog_enable(3000, false);
#if GCU_STANDBY_USB_LOW_CLOCK
    set_sys_clock_48mhz();
    clock_stop(clk_adc);
    clock_stop(clk_rtc);
#elif !GCU_STANDBY_USB_TRACE
    power_save_clocks();
#endif
    init_bus();
    sleep_ms(10);
    uint32_t elapsed;
#if GCU_STANDBY_USB_TRACE
    if (!trace_wait_for_usb())
    {
        watchdog_reboot(0, 0, 0);
        while (true) tight_loop_contents();
    }
#endif
#if GCU_STANDBY_BATTERY_TRIAL
    (void)elapsed;
    standby_battery_trial();
#else
    standby_result_t result = wait_for_home(&elapsed, STANDBY_LIMIT_MS, STANDBY_SOURCE_USB);
    gpio_set_dir(PGPIO_SCAN_C, GPIO_IN);
    watchdog_update();
    bool start_radio = result == STANDBY_HOME;
#if GCU_STANDBY_RADIO_TEST
    if (result == STANDBY_TIMEOUT)
    {
        puts("GCU-STANDBY automatic radio test");
        start_radio = true;
    }
#endif

#if GCU_STANDBY_USB_TRACE
    if (result == STANDBY_HOME)
    {
        printf("GCU-STANDBY home detected elapsed_ms=%lu\n", (unsigned long)elapsed);
        stdio_flush();
        sleep_ms(50);
    }
#endif

    // If VIN disappeared, leave immediately and let the installed firmware
    // resume its normal battery protection. No USB log is possible then.
    if (result != STANDBY_NO_VIN)
    {
#if !GCU_STANDBY_USB_TRACE
        runtime_init_clocks();
        init_bus();
#endif
        bool radio_powered = start_radio && vin_good();
        uint16_t version = radio_powered ? radio_version(make_timeout_time_ms(3000)) : 0;
#if GCU_STANDBY_HCI_PROBE
        if (version == 0xb005)
        {
#if GCU_STANDBY_BATTERY_CYCLE
            standby_battery_cycles(version);
#else
            init_bus();
#if GCU_STANDBY_HCI_CLASSIC_FEATURES
            radio_probe(i2c1, RADIO_ADDRESS, vin_good, RADIO_PROBE_CLASSIC_FEATURES);
#elif GCU_STANDBY_HCI_COEXISTENCE
            radio_probe(i2c1, RADIO_ADDRESS, vin_good, RADIO_PROBE_COEXISTENCE);
#elif GCU_STANDBY_HCI_POST_BLE
            radio_probe(i2c1, RADIO_ADDRESS, vin_good, RADIO_PROBE_POST_BLE);
#elif GCU_STANDBY_HCI_PERIPHERAL
            radio_probe(i2c1, RADIO_ADDRESS, vin_good, RADIO_PROBE_PERIPHERAL);
#else
            radio_probe(i2c1, RADIO_ADDRESS, vin_good, RADIO_PROBE_INITIATOR);
#endif
#endif
        }
#endif
#if GCU_STANDBY_USB_TRACE
        uint32_t bus_status = i2c_get_hw(i2c1)->status;
#endif
        gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
        // Recover the RP2040 master after resetting the ESP32 target. The
        // PMIC is a separate target on this bus, and its first transaction
        // can otherwise fail even after the radio read completed its STOP.
        if (radio_powered)
            init_bus();
#if GCU_STANDBY_USB_TRACE
        if (start_radio)
        {
            vin_sample_t after_disable = vin_sample();
            printf("GCU-STANDBY radio-query-complete version=0x%04x\n", (unsigned)version);
            printf("GCU-STANDBY radio-read-bus-active=%d\n",
                   (bus_status & I2C_IC_STATUS_MST_ACTIVITY_BITS) != 0);
            trace_power("radio-disabled", after_disable);
        }
        if (stdio_usb_connected())
#else
        if (stdio_usb_init())
#endif
        {
            const char *const reasons[] = {"wait", "home", "power", "no-vin", "timeout", "home-held"};
            for (int i = 0; i < 160; ++i)
            {
                bool external_power = vin_good();
                if (stdio_usb_connected())
                {
                    printf("GCU-STANDBY reason=%s elapsed_ms=%lu radio=0x%04x\n",
                           reasons[result], (unsigned long)elapsed, (unsigned)version);
                    if (!external_power)
                    {
                        puts("GCU-STANDBY abort: could not confirm external power");
                        stdio_flush();
                    }
                    if (getchar_timeout_us(0) == 'q') break;
                }
                if (!external_power) break;
                watchdog_update();
                sleep_ms(250);
            }
        }
    }
#endif
    watchdog_reboot(0, 0, 0);
    while (true) tight_loop_contents();
}
