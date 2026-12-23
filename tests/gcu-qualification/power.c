/* Exercise the production PMIC decoder and shutdown controller using PMIC/gauge fixtures. */
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "hoja.h"
#include "devices/battery.h"
#include "devices/fuelgauge.h"
#include "devices/rgb.h"
#include "hal/i2c_hal.h"
#include "input/idle_manager.h"
#include "utilities/sysmon.h"

static uint8_t pmic_status;
static int read_ok = 1, write_ok = 1;
static uint8_t last_charge_code;
static unsigned shutdowns, writes;
static bool idle, pulsing;
static rgb_s color;
static battery_status_s battery;
static fuelgauge_status_s gauge = {.connected = true, .percent = 5};
static const hoja_config_s config = {.battery.i2c_instance = 1};

const hoja_config_s *hoja_config_get(void) { return &config; }
void battery_get_status(battery_status_s *out) { *out = battery; }
void battery_update_status(void) { battery = battery_driver_get_status(); }
bool battery_init_complete(void) { return true; }
void fuelgauge_get_status(fuelgauge_status_s *out) { *out = gauge; }
void fuelgauge_update_status(void) {}
bool idle_manager_is_idle(void) { return false; }
void rgb_set_idle(bool value) { idle = value; }
void rgb_set_pulsing(rgb_s value) { pulsing = true; color = value; }
void rgb_clear_pulsing(void) { pulsing = false; }
bool rgb_get_pulsing(rgb_s *out) { *out = color; return pulsing; }
void hoja_shutdown(void) { ++shutdowns; }
void hoja_deinit(callback_t cb) { cb(); }

int i2c_hal_write_read_timeout_us(uint8_t bus, uint8_t address, const uint8_t *src, size_t n,
                                  uint8_t *dst, size_t len, int timeout)
{
    assert(bus == 1 && address == 0x6a && *src == 0 && n == 1 && len == 1 && timeout > 0);
    *dst = pmic_status;
    return read_ok ? 1 : -1;
}

int i2c_hal_write_timeout_us(uint8_t bus, uint8_t address, const uint8_t *src, size_t n,
                             bool nostop, int timeout)
{
    assert(bus == 1 && address == 0x6a && src[0] == 4 && n == 2 && !nostop && timeout > 0);
    last_charge_code = src[1];
    ++writes;
    return write_ok ? 2 : -1;
}

static void check_status(uint8_t status, bool plugged, bool charging, bool complete)
{
    pmic_status = status;
    battery_status_s read = battery_driver_get_status();
    assert(read.connected && read.plugged == plugged && read.charging == charging &&
           read.charging_done == complete);
}

static void charge(void)
{
    check_status(0x61, true, false, true);
    check_status(0x60, false, false, false);
    check_status(0x21, true, true, false);
    check_status(0x41, true, true, false);
    check_status(0x01, true, false, false);
    check_status(0x61, true, false, true);
    read_ok = 0;
    assert(!battery_driver_get_status().connected);
    read_ok = 1;

    const uint16_t rates[] = {0, 5, 20, 35, 36, 39, 40, 49, 50, 100, 350, 351, 65535};
    const uint8_t codes[] = {0x85, 0, 15, 30, 30, 30, 31, 31, 32, 37, 62, 62, 62};
    for (size_t i = 0; i < sizeof(codes); i++)
    {
        assert(battery_driver_set_charge_rate(rates[i]));
        assert(last_charge_code == codes[i]);
        check_status(0x61, true, false, rates[i] != 0);
    }
    assert(!battery_driver_set_charge_rate(4) && writes == sizeof(codes));
    write_ok = 0;
    assert(!battery_driver_set_charge_rate(0));
    check_status(0x61, true, false, true);
    write_ok = 1;
    assert(battery_driver_set_charge_rate(0));
    check_status(0x61, true, false, false);
    check_status(0x21, true, false, false);
}

static void shutdown_case(const char *scenario)
{
    bool unplug = !strcmp(scenario, "unplug");
    bool rescue = !strcmp(scenario, "rescue");
    bool failed_read = !strcmp(scenario, "failed-read");
    bool recovered_pmic = !strcmp(scenario, "recovered-pmic");
    if (unplug) pmic_status = 1;
    if (recovered_pmic) read_ok = 0;
    battery_update_status();
    sysmon_init();
    if (recovered_pmic) read_ok = 1;
    if (rescue) rgb_set_pulsing(COLOR_CYAN);
    sysmon_task(0);
    pmic_status = 0;
    sysmon_task(1000000);
    if (unplug)
    {
        assert(shutdowns == 1);
        return;
    }
    assert(idle && pulsing && color.color == ((rgb_s)COLOR_RED).color);
    sysmon_task(2000000); // Establish the same deadline in all low-battery cases.
    sysmon_set_critical_shutdown(); // Repeated notifications cannot extend it.
    assert(!shutdowns);
    sysmon_task(7499999);
    if (failed_read || rescue) pmic_status = 1;
    if (failed_read) read_ok = 0;
    sysmon_task(8500000);
    if (rescue)
    {
        assert(shutdowns == 0 && !idle && color.color == ((rgb_s)COLOR_CYAN).color);
        sysmon_task(9500000);
        sysmon_task(10500000);
        assert(shutdowns == 0);
        pmic_status = 0;
        sysmon_task(11500000);
        sysmon_task(12500000);
    }
    assert(shutdowns == 1);
    sysmon_task(18000000);
    assert(shutdowns == 1);
}

int main(int argc, char **argv)
{
    assert(argc == 2);
    if (!strcmp(argv[1], "charge")) charge();
    else shutdown_case(argv[1]);
    printf("PASS %s\n", argv[1]);
}
