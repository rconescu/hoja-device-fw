#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>

#include "devices/battery.h"
#include "devices/fuelgauge.h"
#include "drivers/bluetooth/esp32_battery.h"
#include "ns_lib.h"
#include "ns2_lib.h"
#include "ns2_lib_memory.h"
#include "ns2_lib_protocol.h"

static battery_status_s pmic;
static fuelgauge_status_s gauge;
static battery_pack_t pack = BATTERY_PACK_PRESENT;

void battery_get_status(battery_status_s *out)
{
    *out = pmic;
}

void fuelgauge_get_status(fuelgauge_status_s *out)
{
    *out = gauge;
}

battery_pack_t battery_pack_state(void)
{
    return pack;
}

static void test_voltage_display(void)
{
    assert(esp32_battery_percent(3200) == 0);
    assert(esp32_battery_percent(3450) == 5);
    assert(esp32_battery_percent(3815) == 55);
    assert(esp32_battery_percent(4150) == 100);
    for (uint16_t mv = 3000; mv < 4400; mv++)
        assert(esp32_battery_percent(mv) <= esp32_battery_percent(mv + 1));

    esp32_battery_display_s display = {0};
    assert(!esp32_battery_display_add(&display, 0));
    assert(!esp32_battery_display_add(&display, 5000));
    assert(!display.initialized);
    assert(esp32_battery_display_add(&display, 3790));
    assert(display.percent == 50);
    assert(esp32_battery_display_add(&display, 4150)); // Isolated spike
    assert(esp32_battery_display_add(&display, 3800));
    assert(esp32_battery_display_add(&display, 3800));
    assert(display.percent == 50); // Two-point jitter is inside the deadband
    assert(esp32_battery_display_add(&display, 3670));
    assert(esp32_battery_display_add(&display, 3670));
    assert(display.percent == 20);
    assert(esp32_battery_display_add(&display, 3300));
    assert(esp32_battery_display_add(&display, 3300));
    assert(display.percent == 0);
}

static void check_reports(uint8_t switch_power, uint8_t switch2_power)
{
    uint8_t standard[64];
    uint8_t gamecube[NS2_GC_USB_REPORT_SIZE];
    assert(ns_api_generate_inputreport(standard));
    assert(ns2_protocol_generate_gc_report(gamecube));
    assert(standard[0] == 0x30 && standard[2] == switch_power);
    assert(gamecube[0] == NS2_GC_USB_REPORT_ID && gamecube[2] == switch2_power);
}

static void test_reports(void)
{
    const ns_device_config_s switch_config = {
        .type = NS_DEVTYPE_PROCON,
        .transport = NS_TRANSPORT_BTC,
        .device_mac = {2, 0, 0, 0, 0, 1}, // Local test fixture
    };
    assert(ns_api_init(&switch_config) == NS_CONFIG_OK);
    const ns2_device_config_s switch2_config = {
        .type = NS2_DEVTYPE_GC,
        .transport = NS2_TRANSPORT_USB,
        .device_mac = {2, 0, 0, 0, 0, 1},
        .usb_pairing = NS2_USB_PAIRING_DECLINE,
    };
    assert(ns2_api_init(&switch2_config) == NS2_CONFIG_OK);
    const uint8_t usb_init[NS2_CMD_HEADER_LEN] = {0x03, 0, 0, 0x0D};
    uint8_t reply[NS2_CMD_HEADER_LEN + NS2_MEMORY_READ_MAX + 8];
    assert(ns2_protocol_process_command(usb_init, sizeof(usb_init), reply) == 12);

    pmic.connected = true;
    gauge.display_available = true;
    gauge.display_percent = 82;
    check_reports(0x80, 0x1C);
    gauge.display_percent = 47;
    check_reports(0x60, 0x10);
    gauge.display_percent = 12;
    check_reports(0x40, 0x04);
    gauge.display_percent = 8;
    check_reports(0x20, 0x04);
    gauge.display_percent = 4;
    check_reports(0x20, 0x00);

    gauge.display_percent = 47;
    pmic.plugged = true;
    pmic.charging = true;
    check_reports(0x71, 0x13);
    pmic.charging = false;
    pmic.charging_done = true;
    check_reports(0x61, 0x11);
    gauge.display_available = false;
    check_reports(0x81, 0x25);
    gauge.display_available = true;
    pack = BATTERY_PACK_ABSENT;
    pmic.charging = true;
    check_reports(0x81, 0x25);
}

int main(void)
{
    test_voltage_display();
    test_reports();
    return 0;
}
