#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>

#include "drivers/bluetooth/esp32_battery.h"

static hlink_s host, bridge;
static bool sample_received;
static bool monitor_requested;

static bool host_receive(void *ctx, uint8_t channel, const uint8_t *data, uint16_t size)
{
    (void)ctx;
    if (channel != HLINK_CH_CTRL)
        return true;

    if (esp32_battery_bridge_version(data, size) == 0xB005)
    {
        const uint8_t start[] = {HLINK_CTRL_BATMON, 1, 36};
        assert(hlink_send(&host, HLINK_CH_CTRL, start, sizeof(start)));
    }
    else if (data[0] == HLINK_CTRL_BATTERY)
    {
        assert(size == 3);
        esp32_battery_display_s display = {0};
        assert(esp32_battery_display_add(&display, (data[1] << 8) | data[2]));
        assert(display.percent == 50);
        sample_received = true;
    }
    return true;
}

static bool bridge_receive(void *ctx, uint8_t channel, const uint8_t *data, uint16_t size)
{
    (void)ctx;
    if (channel != HLINK_CH_CTRL)
        return true;

    switch (data[0])
    {
    case HLINK_CTRL_HELLO:
    {
        assert(size == 2 && data[1] == HLINK_PROTOCOL_VERSION);
        const uint8_t hello[] = {HLINK_CTRL_HELLO_RSP, HLINK_PROTOCOL_VERSION, 0xB0, 0x05};
        assert(hlink_send(&bridge, HLINK_CH_CTRL, hello, sizeof(hello)));
        break;
    }
    case HLINK_CTRL_BATMON:
    {
        assert(size == 3 && data[1] == 1 && data[2] == 36);
        monitor_requested = true;
        const uint8_t reading[] = {HLINK_CTRL_BATTERY, 3790 >> 8, 3790 & 255};
        assert(hlink_send(&bridge, HLINK_CH_CTRL, reading, sizeof(reading)));
        break;
    }
    default:
        // A power-only session must never request START_RADIO.
        assert(false);
    }
    return true;
}

static void exchange(void)
{
    uint8_t frame[HLINK_FRAME_SIZE];
    hlink_build(&host, frame);
    assert(hlink_receive(&bridge, frame));
    hlink_build(&bridge, frame);
    assert(hlink_receive(&host, frame));
}

int main(void)
{
    const uint8_t old[] = {HLINK_CTRL_HELLO_RSP, HLINK_PROTOCOL_VERSION, 0xA0, 0x2C};
    const uint8_t wrong_protocol[] = {HLINK_CTRL_HELLO_RSP, HLINK_PROTOCOL_VERSION + 1, 0xB0, 0x05};
    const uint8_t invalid_version[] = {HLINK_CTRL_HELLO_RSP, HLINK_PROTOCOL_VERSION, 0xFF, 0xFF};
    assert(esp32_battery_bridge_version(old, sizeof(old)) == 0);
    assert(esp32_battery_bridge_version(wrong_protocol, sizeof(wrong_protocol)) == 0);
    assert(esp32_battery_bridge_version(invalid_version, sizeof(invalid_version)) == 0);
    assert(esp32_battery_bridge_version(old, 1) == 0);

    uint8_t host_queue[64], bridge_queue[64];
    hlink_init(&host, host_queue, sizeof(host_queue), 12, host_receive, NULL);
    hlink_init(&bridge, bridge_queue, sizeof(bridge_queue), 22, bridge_receive, NULL);
    for (int i = 0; i < 8; i++)
        exchange();
    assert(!monitor_requested);

    const uint8_t hello[] = {HLINK_CTRL_HELLO, HLINK_PROTOCOL_VERSION};
    assert(hlink_send(&host, HLINK_CH_CTRL, hello, sizeof(hello)));
    for (int i = 0; i < 20; i++)
        exchange();
    assert(monitor_requested && sample_received);
    return 0;
}
