#include <stdio.h>
#include "board_config.h"
#include "main.h"
#include "standby.h"
#include "hardware/clocks.h"
#include "hardware/i2c.h"
#include "hardware/pll.h"
#include "hardware/watchdog.h"
#include "pico/runtime_init.h"
#include "pico/stdio_usb.h"
#include "pico/stdlib.h"

// GCU-R4K has the PMIC and ESP32 on I2C1. Only read STATUS0 and send the
// ordinary volatile radio version request. No application or PMIC writes.
enum { PMIC_ADDRESS = 0x6a, RADIO_ADDRESS = 0x76, VIN_POLL_MS = 100 };

static void init_bus(void)
{
    i2c_init(i2c1, 100000);
    gpio_set_function(22, GPIO_FUNC_I2C);
    gpio_set_function(23, GPIO_FUNC_I2C);
}

static bool vin_good(void)
{
    uint8_t reg = 0;
    uint8_t status;
    return i2c_write_timeout_us(i2c1, PMIC_ADDRESS, &reg, 1, true, 2000) == 1 &&
           i2c_read_timeout_us(i2c1, PMIC_ADDRESS, &status, 1, false, 2000) == 1 &&
           (status & 1);
}

static void input_pullup(uint pin)
{
    gpio_init(pin);
    gpio_pull_up(pin);
}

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

static standby_result_t wait_for_home(uint32_t *elapsed)
{
    bool vin = false;
    bool previous_home = false;
    uint32_t next_vin = 0;
    const uint32_t start = to_ms_since_boot(get_absolute_time());
    bool first = true;
    while (true)
    {
        *elapsed = first ? 0 : to_ms_since_boot(get_absolute_time()) - start;
        bool power = !gpio_get(PGPIO_BUTTON_MODE);
        bool home = !gpio_get(PGPIO_PUSH_I);
        if (*elapsed >= next_vin || home || power)
        {
            vin = vin_good();
            next_vin = *elapsed + VIN_POLL_MS;
        }
        standby_result_t result = standby_sample(*elapsed, vin, power, home, previous_home);
        if (result != STANDBY_WAIT)
            return result;
        first = false;
        previous_home = home;
        watchdog_update();
        sleep_ms(STANDBY_SAMPLE_MS);
    }
}

static uint16_t radio_version(void)
{
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);
    sleep_ms(600);
    const uint8_t request[32] = {0xfd};
    uint8_t reply[24];
    for (int retry = 0; retry < 40; ++retry)
    {
        if (i2c_write_timeout_us(i2c1, RADIO_ADDRESS, request, sizeof(request), false, 10000) == sizeof(request))
        {
            sleep_ms(4);
            if (i2c_read_timeout_us(i2c1, RADIO_ADDRESS, reply, sizeof(reply), false, 10000) == sizeof(reply))
            {
                uint16_t version = (reply[1] << 8) | reply[2];
                if (version != 0 && version != 0xffff) return version;
            }
        }
        watchdog_update();
        sleep_ms(20);
    }
    return 0;
}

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
    power_save_clocks();
    init_bus();
    sleep_ms(10);
    uint32_t elapsed;
    standby_result_t result = wait_for_home(&elapsed);
    gpio_set_dir(PGPIO_SCAN_C, GPIO_IN);
    watchdog_update();

    // If VIN disappeared, leave immediately and let the installed firmware
    // resume its normal battery protection. No USB log is possible then.
    if (result != STANDBY_NO_VIN)
    {
        runtime_init_clocks();
        init_bus();
        uint16_t version = result == STANDBY_HOME && vin_good() ? radio_version() : 0;
        gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);
        if (stdio_usb_init())
        {
            const char *const reasons[] = {"wait", "home", "power", "no-vin", "timeout", "home-held"};
            for (int i = 0; i < 160 && vin_good(); ++i)
            {
                if (stdio_usb_connected())
                {
                    printf("GCU-STANDBY reason=%s elapsed_ms=%lu radio=0x%04x\n",
                           reasons[result], (unsigned long)elapsed, (unsigned)version);
                    if (getchar_timeout_us(0) == 'q') break;
                }
                watchdog_update();
                sleep_ms(250);
            }
        }
    }
    watchdog_reboot(0, 0, 0);
    while (true) tight_loop_contents();
}
