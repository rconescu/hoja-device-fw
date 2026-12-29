// Production-only GCU-R4K bridge exchange for battery sampling and native wake.
// The broader HCI experiments remain in recovery/ram-standby/radio_probe.c.
#include "radio_probe.h"

#include <string.h>

#if defined(GCU_WAKE_RADIO_HOST_TEST)
#include "wake_radio_host_shim.h"
#else
#include "board_config.h"
#include "drivers/bluetooth/hlink.h"
#include "hardware/regs/i2c.h"
#include "hardware/watchdog.h"
#include "ns2_lib.h"
#include "pico/stdlib.h"
#endif

enum {
    HCI_STATUS_OK = 0,
    HCI_NO_HANDLE = 0xffff,
    HCI_I2C_HZ = 1000000,
    HCI_DISCONNECT = 0x0406,
    HCI_SET_EVENT_MASK = 0x0c01,
    HCI_RESET = 0x0c03,
    HCI_READ_LOCAL_VERSION = 0x1001,
    HCI_READ_BD_ADDR = 0x1009,
    HCI_LE_SET_EVENT_MASK = 0x2001,
    HCI_LE_SET_ADVERTISING_PARAMETERS = 0x2006,
    HCI_LE_SET_ADVERTISING_DATA = 0x2008,
    HCI_LE_SET_ADVERTISING_ENABLE = 0x200a,
    HCI_EVENT_DISCONNECTION_COMPLETE = 0x05,
    HCI_EVENT_COMMAND_COMPLETE = 0x0e,
    HCI_EVENT_COMMAND_STATUS = 0x0f,
    HCI_EVENT_LE_META = 0x3e,
    HCI_LE_SUBEVENT_CONNECTION_COMPLETE = 0x01,
};

#ifndef GCU_NS2_WAKE_ADVERTISE_MS
#define GCU_NS2_WAKE_ADVERTISE_MS 9000
#endif
#if GCU_NS2_WAKE_ADVERTISE_MS < 1000 || GCU_NS2_WAKE_ADVERTISE_MS > 9000
#error "GCU_NS2_WAKE_ADVERTISE_MS must be within 1000..9000 ms"
#endif

#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
extern void gcu_poweron_wake_rgb_tick(void);
extern void gcu_poweron_wake_advertising_started(void);
#endif

typedef struct {
    hlink_s link;
    uint8_t queue[256];
    i2c_inst_t *bus;
    uint8_t address;
    bool (*power_source_valid)(void);
    uint16_t bridge;
    uint16_t battery_mv;
    int ready_status;
    uint16_t command;
    int command_status;
    uint8_t result[16];
    uint8_t result_size;
    uint16_t connection_handle;
    unsigned hci_events;
    unsigned good_frames;
    radio_wake_result_t *wake_result;
} wake_radio_s;

static wake_radio_s radio;

static uint16_t le16(const uint8_t *value)
{
    return (uint16_t)(value[0] | value[1] << 8);
}

static bool power_valid(wake_radio_s *r)
{
    // Charger and HLINK share this bus. Retest a transition once before aborting.
    i2c_init(r->bus, 100000);
    bool powered = r->power_source_valid();
    if (!powered) {
        sleep_ms(2);
        i2c_init(r->bus, 100000);
        powered = r->power_source_valid();
    }
    i2c_init(r->bus, HCI_I2C_HZ);
    i2c_hw_t *hw = i2c_get_hw(r->bus);
    hw->enable = 0;
    hw->tar = r->address;
    hw->enable = 1;
    return powered;
}

static bool on_packet(void *host, uint8_t channel, const uint8_t *data, uint16_t size)
{
    wake_radio_s *r = host;
    if (channel == HLINK_CH_IDLE) {
        r->bridge = 0;
        r->battery_mv = 0;
        r->ready_status = -1;
        r->connection_handle = HCI_NO_HANDLE;
    } else if (channel == HLINK_CH_CTRL && size >= 2) {
        if (data[0] == HLINK_CTRL_HELLO_RSP && size >= 4 && data[1] == HLINK_PROTOCOL_VERSION)
            r->bridge = (uint16_t)(data[2] << 8 | data[3]);
        else if (data[0] == HLINK_CTRL_BATTERY && size >= 3)
            r->battery_mv = (uint16_t)(data[1] << 8 | data[2]);
        else if (data[0] == HLINK_CTRL_RADIO_READY)
            r->ready_status = data[1];
    } else if (channel == HLINK_CH_HCI_EVT) {
        ++r->hci_events;
        if (size < 2 || data[1] != size - 2)
            return true;
        if (data[0] == HCI_EVENT_DISCONNECTION_COMPLETE && size == 6 && data[2] == HCI_STATUS_OK &&
            le16(data + 3) == r->connection_handle) {
            r->connection_handle = HCI_NO_HANDLE;
            if (r->wake_result)
                r->wake_result->disconnect_reason = data[5];
        } else if (data[0] == HCI_EVENT_LE_META && size == 21 &&
                   data[2] == HCI_LE_SUBEVENT_CONNECTION_COMPLETE) {
            if (r->wake_result)
                r->wake_result->connection_status = data[3];
            if (data[3] == HCI_STATUS_OK && data[6] == 1) {
                r->connection_handle = le16(data + 4);
                if (r->wake_result) {
                    r->wake_result->connected = true;
                    r->wake_result->connection_interval_units = le16(data + 14);
                }
            }
        }
        if (size >= 6 && data[0] == HCI_EVENT_COMMAND_COMPLETE && le16(data + 3) == r->command) {
            r->command_status = data[5];
            uint16_t result_size = size - 6;
            if (result_size <= sizeof(r->result)) {
                memcpy(r->result, data + 6, result_size);
                r->result_size = (uint8_t)result_size;
            }
        } else if (size >= 6 && data[0] == HCI_EVENT_COMMAND_STATUS && le16(data + 4) == r->command)
            r->command_status = data[2];
    }
    return true;
}

#if !defined(GCU_WAKE_RADIO_HOST_TEST)
static bool wait_for_stop(i2c_hw_t *hw, absolute_time_t deadline)
{
    while (!(hw->raw_intr_stat & I2C_IC_RAW_INTR_STAT_STOP_DET_BITS)) {
        if (time_reached(deadline))
            return false;
        tight_loop_contents();
    }
    (void)hw->clr_stop_det;
    return true;
}

static bool transfer_frame(wake_radio_s *r, uint8_t frame[HLINK_FRAME_SIZE], bool read)
{
    i2c_hw_t *hw = i2c_get_hw(r->bus);
    absolute_time_t deadline = make_timeout_time_us(2500);
    unsigned submitted = 0, received = 0;
    (void)hw->clr_tx_abrt;
    do {
        if (hw->raw_intr_stat & I2C_IC_RAW_INTR_STAT_TX_ABRT_BITS)
            break;
        if (read && i2c_get_read_available(r->bus))
            frame[received++] = (uint8_t)hw->data_cmd;
        if (submitted < HLINK_FRAME_SIZE && i2c_get_write_available(r->bus) &&
            (!read || submitted - received < 12)) {
            uint32_t command = read ? I2C_IC_DATA_CMD_CMD_BITS : frame[submitted];
            if (++submitted == HLINK_FRAME_SIZE)
                command |= I2C_IC_DATA_CMD_STOP_BITS;
            hw->data_cmd = command;
        }
        if (time_reached(deadline))
            return false;
    } while (submitted < HLINK_FRAME_SIZE || (read && received < HLINK_FRAME_SIZE));
    if (!wait_for_stop(hw, deadline))
        return false;
    if (hw->raw_intr_stat & I2C_IC_RAW_INTR_STAT_TX_ABRT_BITS) {
        const uint32_t source = hw->tx_abrt_source;
        (void)hw->clr_tx_abrt;
        if (read || submitted != HLINK_FRAME_SIZE ||
            !(source & I2C_IC_TX_ABRT_SOURCE_ABRT_TXDATA_NOACK_BITS))
            return false;
    }
    return submitted == HLINK_FRAME_SIZE && (!read || received == HLINK_FRAME_SIZE);
}

static void exchange(wake_radio_s *r)
{
    uint8_t frame[HLINK_FRAME_SIZE];
    hlink_build(&r->link, frame);
    if (transfer_frame(r, frame, false)) {
        busy_wait_us_32(20);
        if (transfer_frame(r, frame, true) && hlink_receive(&r->link, frame))
            ++r->good_frames;
    } else
        sleep_us(1000);
    watchdog_update();
}
#else
static void exchange(wake_radio_s *r)
{
    (void)r;
    wake_radio_test_exchange();
}
#endif

static int hci_command(wake_radio_s *r, uint16_t opcode, const uint8_t *args, uint8_t size)
{
    uint8_t request[35] = {(uint8_t)opcode, (uint8_t)(opcode >> 8), size};
    if (size > sizeof(request) - 3 || !power_valid(r))
        return -1;
    if (size)
        memcpy(request + 3, args, size);
    r->command = opcode;
    r->command_status = -1;
    r->result_size = 0;
    if (!hlink_send(&r->link, HLINK_CH_HCI_CMD, request, size + 3u))
        return -1;
    absolute_time_t deadline = make_timeout_time_ms(1300);
    while (r->command_status < 0 && !time_reached(deadline))
        exchange(r);
    return r->command_status;
}

static bool start(wake_radio_s *r, i2c_inst_t *bus, uint8_t address,
                  bool (*power_source_valid)(void))
{
    memset(r, 0, sizeof(*r));
    r->bus = bus;
    r->address = address;
    r->power_source_valid = power_source_valid;
    r->ready_status = -1;
    r->connection_handle = HCI_NO_HANDLE;
    if (!power_valid(r))
        return false;
    uint8_t session = (uint8_t)time_us_32();
    hlink_init(&r->link, r->queue, sizeof(r->queue), session ? session : 1, on_packet, r);
    const uint8_t hello[] = {HLINK_CTRL_HELLO, HLINK_PROTOCOL_VERSION};
    hlink_send(&r->link, HLINK_CH_CTRL, hello, sizeof(hello));
    // Ordinary ESP32 version probing permits a longer bridge startup after
    // EN rises. A 300 ms HELLO deadline can discard a slow but healthy boot.
    // This bounded wait adds time only when the bridge is late or absent.
    absolute_time_t deadline = make_timeout_time_ms(1500);
    while (!r->bridge && !time_reached(deadline))
        exchange(r);
    return r->bridge == 0xb005;
}

uint16_t radio_probe(i2c_inst_t *bus, uint8_t address, bool (*power_source_valid)(void),
                     radio_probe_mode_t mode)
{
    if (mode != RADIO_PROBE_BATTERY || !bus || !power_source_valid ||
        !start(&radio, bus, address, power_source_valid))
        return 0;
    const uint8_t batmon[] = {HLINK_CTRL_BATMON, 1, BLUETOOTH_DRIVER_BATMON_ADC_GPIO};
    hlink_send(&radio.link, HLINK_CH_CTRL, batmon, sizeof(batmon));
    absolute_time_t deadline = make_timeout_time_ms(1800);
    absolute_time_t power_check = make_timeout_time_ms(100);
    while (!radio.battery_mv && !time_reached(deadline)) {
        if (time_reached(power_check)) {
            if (!power_valid(&radio))
                return 0;
            power_check = make_timeout_time_ms(100);
        }
        exchange(&radio);
    }
    return radio.battery_mv;
}

bool radio_probe_ns2_wake(i2c_inst_t *bus, uint8_t address, bool (*power_source_valid)(void),
                          const uint8_t own_mac[6], const uint8_t host_mac[6],
                          radio_wake_result_t *result)
{
    if (!bus || !power_source_valid || !own_mac || !host_mac || !result)
        return false;
    memset(result, 0, sizeof(*result));
    result->radio_start_status = -1;
    result->advertising_parameters_status = -1;
    result->advertising_data_status = -1;
    result->advertising_enable_status = -1;
    result->connection_status = -1;
    if (!start(&radio, bus, address, power_source_valid))
        return false;
    radio.wake_result = result;
    if (!power_valid(&radio))
        goto done;
    uint8_t start_radio[] = {HLINK_CTRL_START_RADIO, 0, 0, 0, 0, 0, 0};
    memcpy(start_radio + 1, own_mac, 6);
    hlink_send(&radio.link, HLINK_CH_CTRL, start_radio, sizeof(start_radio));
    absolute_time_t deadline = make_timeout_time_ms(900);
    while (radio.ready_status < 0 && !time_reached(deadline))
        exchange(&radio);
    result->radio_start_status = radio.ready_status;
    if (radio.ready_status != HCI_STATUS_OK ||
        hci_command(&radio, HCI_READ_LOCAL_VERSION, NULL, 0) != HCI_STATUS_OK ||
        hci_command(&radio, HCI_RESET, NULL, 0) != HCI_STATUS_OK ||
        hci_command(&radio, HCI_READ_BD_ADDR, NULL, 0) != HCI_STATUS_OK ||
        radio.result_size != 6)
        goto done;
    bool match = true;
    for (unsigned i = 0; i < 6; ++i)
        match &= radio.result[5 - i] == own_mac[i];
    result->radio_identity_matches = match;
    if (!match)
        goto done;

    ns2_device_config_s cfg = {0};
    cfg.type = NS2_DEVTYPE_GC;
    cfg.transport = NS2_TRANSPORT_BLE;
    memcpy(cfg.device_mac, own_mac, 6);
    memcpy(cfg.host_mac, host_mac, 6);
    if (ns2_api_init(&cfg) != NS2_CONFIG_OK)
        goto done;
    uint8_t data[32] = {0};
    data[0] = ns2_api_get_advertisement(data + 1, true);
    if (data[0] != NS2_ADV_DATA_MAX_SIZE)
        goto done;
    const uint8_t event_mask[] = {0x10, 0, 0, 0, 0, 0, 0, 0x20};
    const uint8_t le_event_mask[] = {0x05, 0, 0, 0, 0, 0, 0, 0};
    const uint8_t parameters[15] = {[0] = 0x30, [2] = 0x30, [13] = 7};
    const uint8_t enable = 1;
    if (hci_command(&radio, HCI_SET_EVENT_MASK, event_mask, sizeof(event_mask)) != HCI_STATUS_OK ||
        hci_command(&radio, HCI_LE_SET_EVENT_MASK, le_event_mask, sizeof(le_event_mask)) != HCI_STATUS_OK)
        goto done;
    result->advertising_parameters_status = hci_command(&radio, HCI_LE_SET_ADVERTISING_PARAMETERS,
                                                         parameters, sizeof(parameters));
    if (result->advertising_parameters_status != HCI_STATUS_OK)
        goto done;
    result->advertising_data_status = hci_command(&radio, HCI_LE_SET_ADVERTISING_DATA, data, sizeof(data));
    if (result->advertising_data_status != HCI_STATUS_OK)
        goto done;
    result->advertising_enable_status = hci_command(&radio, HCI_LE_SET_ADVERTISING_ENABLE, &enable, 1);
    if (result->advertising_enable_status != HCI_STATUS_OK)
        goto done;
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
    gcu_poweron_wake_advertising_started();
#endif
    deadline = make_timeout_time_ms(GCU_NS2_WAKE_ADVERTISE_MS);
    absolute_time_t power_check = make_timeout_time_ms(100);
    while (!time_reached(deadline)) {
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
        gcu_poweron_wake_rgb_tick();
#endif
        if (time_reached(power_check)) {
            if (!power_valid(&radio)) {
                result->power_interrupted = true;
                break;
            }
            power_check = make_timeout_time_ms(100);
        }
        exchange(&radio);
    }
    if (radio.connection_handle != HCI_NO_HANDLE) {
        const uint8_t disconnect[] = {(uint8_t)radio.connection_handle,
                                      (uint8_t)(radio.connection_handle >> 8), 0x13};
        hci_command(&radio, HCI_DISCONNECT, disconnect, sizeof(disconnect));
    } else {
        const uint8_t disable = 0;
        hci_command(&radio, HCI_LE_SET_ADVERTISING_ENABLE, &disable, 1);
    }
done:
    result->hci_events = radio.hci_events;
    result->good_frames = radio.good_frames;
    return result->advertising_enable_status == HCI_STATUS_OK;
}
