// Execute the production wake control path with a modeled bridge and clock.
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>

#define GCU_WAKE_RADIO_HOST_TEST 1
#ifndef GCU_NS2_WAKE_ADVERTISE_MS
#define GCU_NS2_WAKE_ADVERTISE_MS 5000
#endif
#define ADVERTISE_US ((uint64_t)GCU_NS2_WAKE_ADVERTISE_MS * 1000u)
#include "../../../rp2040/gcu_1/wake_radio.c"

static i2c_inst_t bus;
static i2c_hw_t hw;
static uint64_t now_us;
static uint64_t bridge_ready_us;
static int last_ctrl = -1, last_hci = -1;
static unsigned commands, wake_enables, wake_disables, power_checks;
static unsigned yellow_calls;
static uint16_t command_trace[32];
static bool wrong_bridge, wrong_identity, lose_power, no_radio_ready, establish_le, le_sent;
static bool reject_advertising_enable;

#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
void gcu_poweron_wake_rgb_tick(void) {}
void gcu_poweron_wake_advertising_started(void)
{
    assert(wake_enables > yellow_calls && radio.wake_result &&
           radio.wake_result->advertising_enable_status == HCI_STATUS_OK);
    ++yellow_calls;
}
#endif

uint32_t i2c_init(i2c_inst_t *instance, uint32_t hz)
{ assert(instance == &bus && (hz == 100000 || hz == 1000000)); return hz; }
i2c_hw_t *i2c_get_hw(i2c_inst_t *instance)
{ assert(instance == &bus); return &hw; }
void sleep_ms(uint32_t ms) { now_us += (uint64_t)ms * 1000; }
uint32_t time_us_32(void) { return (uint32_t)now_us; }
absolute_time_t make_timeout_time_ms(uint32_t ms) { return now_us + (uint64_t)ms * 1000; }
bool time_reached(absolute_time_t deadline) { return now_us >= deadline; }
int ns2_api_init(const ns2_device_config_s *cfg)
{ assert(cfg->type == NS2_DEVTYPE_GC && cfg->transport == NS2_TRANSPORT_BLE &&
         cfg->device_mac[0] == 2 && cfg->host_mac[0] == 3); return NS2_CONFIG_OK; }
uint8_t ns2_api_get_advertisement(uint8_t *out, bool wake)
{ assert(wake); memset(out, 0x42, NS2_ADV_DATA_MAX_SIZE); return NS2_ADV_DATA_MAX_SIZE; }

void hlink_init(hlink_s *link, uint8_t *queue, uint32_t size, uint8_t session,
                hlink_rx_cb_t cb, void *host)
{ assert(queue && size == 256 && session && cb && host); memset(link, 0, sizeof(*link)); }
bool hlink_send(hlink_s *link, uint8_t channel, const uint8_t *data, uint16_t size)
{
    assert(link == &radio.link && data);
    if (channel == HLINK_CH_CTRL) {
        last_ctrl = data[0];
        if (last_ctrl == HLINK_CTRL_START_RADIO)
            assert(size == 7 && data[1] == 2);
        else if (last_ctrl == HLINK_CTRL_BATMON)
            assert(size == 3 && data[2] == BLUETOOTH_DRIVER_BATMON_ADC_GPIO);
    } else {
        assert(channel == HLINK_CH_HCI_CMD && size >= 3);
        last_hci = le16(data);
        assert(commands < sizeof(command_trace) / sizeof(command_trace[0]));
        command_trace[commands++] = last_hci;
        if (last_hci == HCI_LE_SET_ADVERTISING_ENABLE) {
            assert(size == 4);
            if (data[3]) ++wake_enables;
            else ++wake_disables;
        }
    }
    return true;
}

static bool power_source(void)
{
    ++power_checks;
    return !lose_power || now_us < 150000;
}

void wake_radio_test_exchange(void)
{
    now_us += 10000;
    ++radio.good_frames;
    if (last_ctrl == HLINK_CTRL_HELLO) {
        if (now_us < bridge_ready_us)
            return;
        const uint8_t reply[] = {HLINK_CTRL_HELLO_RSP, HLINK_PROTOCOL_VERSION,
                                 wrong_bridge ? 0xa0 : 0xb0, wrong_bridge ? 0x2c : 0x05};
        on_packet(&radio, HLINK_CH_CTRL, reply, sizeof(reply));
        last_ctrl = -1;
    } else if (last_ctrl == HLINK_CTRL_BATMON) {
        const uint8_t reply[] = {HLINK_CTRL_BATTERY, 0x0f, 0xa0};
        on_packet(&radio, HLINK_CH_CTRL, reply, sizeof(reply));
        last_ctrl = -1;
    } else if (last_ctrl == HLINK_CTRL_START_RADIO) {
        if (!no_radio_ready) {
            const uint8_t reply[] = {HLINK_CTRL_RADIO_READY, 0};
            on_packet(&radio, HLINK_CH_CTRL, reply, sizeof(reply));
        }
        last_ctrl = -1;
    }
    if (last_hci >= 0) {
        uint8_t event[12] = {HCI_EVENT_COMMAND_COMPLETE, 4, 1,
                             (uint8_t)last_hci, (uint8_t)(last_hci >> 8), 0};
        if (reject_advertising_enable && last_hci == HCI_LE_SET_ADVERTISING_ENABLE)
            event[5] = 0x12;
        uint16_t size = 6;
        if (last_hci == HCI_READ_BD_ADDR) {
            const uint8_t address[6] = {7, 6, 5, 4, 3, 2};
            memcpy(event + 6, address, 6);
            if (wrong_identity) event[6] = 8;
            event[1] = 10;
            size = 12;
        }
        on_packet(&radio, HLINK_CH_HCI_EVT, event, size);
        last_hci = -1;
    }
    if (establish_le && !le_sent && wake_enables && now_us >= 1000000) {
        uint8_t event[21] = {HCI_EVENT_LE_META, 19, HCI_LE_SUBEVENT_CONNECTION_COMPLETE};
        event[4] = 0x34;
        event[5] = 0x12;
        event[6] = 1;
        event[14] = 8;
        on_packet(&radio, HLINK_CH_HCI_EVT, event, sizeof(event));
        le_sent = true;
    }
}

static void reset(void)
{
    memset(&hw, 0, sizeof(hw));
    now_us = 0;
    bridge_ready_us = 0;
    last_ctrl = last_hci = -1;
    commands = wake_enables = wake_disables = power_checks = yellow_calls = 0;
    wrong_bridge = wrong_identity = lose_power = no_radio_ready = establish_le = le_sent = false;
    reject_advertising_enable = false;
}

int main(void)
{
    const uint8_t own[6] = {2, 3, 4, 5, 6, 7};
    const uint8_t host[6] = {3, 3, 3, 3, 3, 3};
    radio_wake_result_t result;
    reset();
    assert(radio_probe(&bus, 0x76, power_source, RADIO_PROBE_BATTERY) == 4000);
    reset(); bridge_ready_us = 900000;
    assert(radio_probe(&bus, 0x76, power_source, RADIO_PROBE_BATTERY) == 4000 &&
           now_us >= bridge_ready_us);
    reset(); bridge_ready_us = 1600000;
    assert(radio_probe(&bus, 0x76, power_source, RADIO_PROBE_BATTERY) == 0 &&
           now_us >= 1500000 && now_us < bridge_ready_us);
    reset(); bridge_ready_us = 900000;
    assert(radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           wake_enables == 1);
    reset(); bridge_ready_us = 1600000;
    assert(!radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           wake_enables == 0 && now_us >= 1500000 && now_us < bridge_ready_us);
    reset();
    assert(radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result));
    const uint16_t expected[] = {HCI_READ_LOCAL_VERSION, HCI_RESET, HCI_READ_BD_ADDR,
        HCI_SET_EVENT_MASK, HCI_LE_SET_EVENT_MASK, HCI_LE_SET_ADVERTISING_PARAMETERS,
        HCI_LE_SET_ADVERTISING_DATA, HCI_LE_SET_ADVERTISING_ENABLE,
        HCI_LE_SET_ADVERTISING_ENABLE};
    assert(commands == sizeof(expected) / sizeof(expected[0]));
    assert(memcmp(command_trace, expected, sizeof(expected)) == 0);
    assert(wake_enables == 1 && wake_disables == 1 &&
           result.radio_identity_matches && !result.power_interrupted &&
           now_us >= ADVERTISE_US && now_us < ADVERTISE_US + 500000u);
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    assert(yellow_calls == 1);
#endif
    // The production radio state is static. A second complete wake exchange
    // must reinitialize it and repeat the exact bounded advertising window.
    const uint64_t first_done_us = now_us;
    assert(radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           wake_enables == 2 && wake_disables == 2 &&
           now_us - first_done_us >= ADVERTISE_US &&
           now_us - first_done_us < ADVERTISE_US + 500000u);
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    assert(yellow_calls == 2);
#endif
    reset(); establish_le = true;
    assert(radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           result.connected && result.connection_interval_units == 8 &&
           wake_enables == 1 && wake_disables == 0 &&
           command_trace[commands - 1] == HCI_DISCONNECT);
    reset(); wrong_bridge = true;
    assert(!radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) && commands == 0);
    reset(); wrong_identity = true;
    assert(!radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           !result.radio_identity_matches && wake_enables == 0);
    assert(yellow_calls == 0);
    reset(); reject_advertising_enable = true;
    assert(!radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           result.advertising_enable_status == 0x12 && wake_enables == 1 &&
           yellow_calls == 0);
    reject_advertising_enable = false;
    assert(radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           wake_enables == 2 && wake_disables == 1 && yellow_calls == 1 &&
           !result.power_interrupted);
    reset(); no_radio_ready = true;
    assert(!radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           result.radio_start_status == -1 && wake_enables == 0);
    assert(yellow_calls == 0);
    reset(); lose_power = true;
    assert(radio_probe_ns2_wake(&bus, 0x76, power_source, own, host, &result) &&
           result.power_interrupted && now_us < ADVERTISE_US);
    puts("PASS production wake bridge protocol and failure boundaries");
    return 0;
}
