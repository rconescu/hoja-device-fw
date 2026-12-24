#include "radio_probe.h"

#include <stdio.h>
#include <string.h>

#include "board_config.h"
#include "drivers/bluetooth/hlink.h"
#include "hardware/regs/i2c.h"
#include "hardware/watchdog.h"
#include "pico/rand.h"
#include "pico/stdlib.h"

enum {
    HCI_DISCONNECT = 0x0406,
    HCI_SET_EVENT_MASK = 0x0c01,
    HCI_RESET = 0x0c03,
    HCI_READ_LOCAL_VERSION = 0x1001,
    HCI_LE_SET_EVENT_MASK = 0x2001,
    HCI_LE_READ_LOCAL_FEATURES = 0x2003,
    HCI_LE_SET_RANDOM_ADDRESS = 0x2005,
    HCI_LE_SET_ADVERTISING_PARAMETERS = 0x2006,
    HCI_LE_SET_ADVERTISING_DATA = 0x2008,
    HCI_LE_SET_ADVERTISING_ENABLE = 0x200a,
    HCI_LE_CREATE_CONNECTION = 0x200d,
    HCI_LE_CREATE_CONNECTION_CANCEL = 0x200e,
    HCI_LE_CLEAR_FILTER_ACCEPT_LIST = 0x2010,
    HCI_LE_ADD_TO_FILTER_ACCEPT_LIST = 0x2011,
    HCI_LE_CONNECTION_UPDATE = 0x2013,
    HCI_LE_READ_SUPPORTED_STATES = 0x201c,
    HCI_EVENT_DISCONNECTION_COMPLETE = 0x05,
    HCI_EVENT_COMMAND_COMPLETE = 0x0e,
    HCI_EVENT_COMMAND_STATUS = 0x0f,
    HCI_EVENT_LE_META = 0x3e,
    HCI_LE_SUBEVENT_CONNECTION_COMPLETE = 0x01,
    HCI_LE_SUBEVENT_CONNECTION_UPDATE_COMPLETE = 0x03,
    HCI_STATUS_OK = 0,
    GCU_R4K_HCI_I2C_HZ = 1000000,
    HCI_NO_HANDLE = 0xffff,
};

typedef struct
{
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
    uint8_t target[6];
    uint16_t connection_handle;
    uint16_t connection_interval;
    int connection_update_status;
    unsigned exchanges;
    unsigned good_frames;
    unsigned full_fifo_nacks;
    unsigned hci_events;
    unsigned bad_hci_events;
} probe_t;

static uint16_t get_le16(const uint8_t *bytes)
{
    return (uint16_t)(bytes[0] | bytes[1] << 8);
}

static void receive_connection_event(probe_t *probe, const uint8_t *data, uint16_t size)
{
    if (data[0] == HCI_EVENT_DISCONNECTION_COMPLETE && size == 6 &&
        get_le16(data + 3) == probe->connection_handle)
    {
        probe->connection_handle = HCI_NO_HANDLE;
    }
    else if (data[0] == HCI_EVENT_LE_META && size >= 6)
    {
        uint16_t handle = get_le16(data + 4);
        if (data[2] == HCI_LE_SUBEVENT_CONNECTION_COMPLETE && size == 21 &&
            data[3] == HCI_STATUS_OK && data[6] == 1)
        {
            probe->connection_handle = handle;
            probe->connection_interval = get_le16(data + 14);
        }
        else if (data[2] == HCI_LE_SUBEVENT_CONNECTION_UPDATE_COMPLETE && size == 12 &&
                 handle == probe->connection_handle)
        {
            probe->connection_update_status = data[3];
            if (data[3] == HCI_STATUS_OK)
                probe->connection_interval = get_le16(data + 6);
        }
    }
}

static bool check_power(probe_t *probe)
{
    // Switch targets only with a fresh RP2040 master state. The charger read
    // is separate from the ESP32's frames on this shared bus.
    i2c_init(probe->bus, 100000);
    bool powered = probe->power_source_valid();
    if (!powered)
    {
        sleep_ms(2);
        i2c_init(probe->bus, 100000);
        powered = probe->power_source_valid();
    }
    i2c_init(probe->bus, GCU_R4K_HCI_I2C_HZ);
    i2c_hw_t *hw = i2c_get_hw(probe->bus);
    hw->enable = 0;
    hw->tar = probe->address;
    hw->enable = 1;
    return powered;
}

static bool on_packet(void *host, uint8_t channel, const uint8_t *data, uint16_t size)
{
    probe_t *probe = host;
    if (channel == HLINK_CH_IDLE)
    {
        probe->bridge = 0;
        probe->battery_mv = 0;
        probe->ready_status = -1;
        probe->connection_handle = HCI_NO_HANDLE;
    }
    else if (channel == HLINK_CH_CTRL && size >= 2)
    {
        if (data[0] == HLINK_CTRL_HELLO_RSP && size >= 4 && data[1] == HLINK_PROTOCOL_VERSION)
            probe->bridge = (uint16_t)(data[2] << 8 | data[3]);
        else if (data[0] == HLINK_CTRL_BATTERY && size >= 3)
            probe->battery_mv = (uint16_t)(data[1] << 8 | data[2]);
        else if (data[0] == HLINK_CTRL_RADIO_READY)
            probe->ready_status = data[1];
    }
    else if (channel == HLINK_CH_HCI_EVT)
    {
        ++probe->hci_events;
        if (size < 2 || data[1] != size - 2)
        {
            ++probe->bad_hci_events;
            return true;
        }
        if (size < 6)
            return true;
        receive_connection_event(probe, data, size);
        if (data[0] == HCI_EVENT_COMMAND_COMPLETE && (uint16_t)(data[3] | data[4] << 8) == probe->command)
        {
            probe->command_status = data[5];
            uint16_t result_size = size - 6;
            if (result_size <= sizeof(probe->result))
            {
                memcpy(probe->result, data + 6, result_size);
                probe->result_size = (uint8_t)result_size;
            }
        }
        else if (data[0] == HCI_EVENT_COMMAND_STATUS && (uint16_t)(data[4] | data[5] << 8) == probe->command)
            probe->command_status = data[2];
    }
    return true;
}

static bool wait_for_stop(i2c_hw_t *hw, absolute_time_t deadline)
{
    while (!(hw->raw_intr_stat & I2C_IC_RAW_INTR_STAT_STOP_DET_BITS))
    {
        if (time_reached(deadline))
            return false;
        tight_loop_contents();
    }
    (void)hw->clr_stop_det;
    return true;
}

static bool transfer_frame(probe_t *probe, uint8_t frame[HLINK_FRAME_SIZE], bool read)
{
    // Queue commands ahead of the hardware as the production DMA engine does.
    // The SDK's single-byte writes and repeated target reconfiguration add gaps.
    i2c_hw_t *hw = i2c_get_hw(probe->bus);
    absolute_time_t deadline = make_timeout_time_us(2500);
    unsigned submitted = 0;
    unsigned received = 0;
    (void)hw->clr_tx_abrt;
    do
    {
        if (hw->raw_intr_stat & I2C_IC_RAW_INTR_STAT_TX_ABRT_BITS)
            break;
        if (read && i2c_get_read_available(probe->bus))
            frame[received++] = (uint8_t)hw->data_cmd;
        if (submitted < HLINK_FRAME_SIZE && i2c_get_write_available(probe->bus) &&
            (!read || submitted - received < 12))
        {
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
    if (hw->raw_intr_stat & I2C_IC_RAW_INTR_STAT_TX_ABRT_BITS)
    {
        const uint32_t source = hw->tx_abrt_source;
        (void)hw->clr_tx_abrt;
        // The ESP32 retains the last byte when its full slave FIFO NACKs it.
        if (read || submitted != HLINK_FRAME_SIZE ||
            !(source & I2C_IC_TX_ABRT_SOURCE_ABRT_TXDATA_NOACK_BITS))
            return false;
        ++probe->full_fifo_nacks;
    }
    return submitted == HLINK_FRAME_SIZE && (!read || received == HLINK_FRAME_SIZE);
}

static void exchange(probe_t *probe)
{
    uint8_t frame[HLINK_FRAME_SIZE];
    hlink_build(&probe->link, frame);
    if (transfer_frame(probe, frame, false))
    {
        busy_wait_us_32(20);
        if (transfer_frame(probe, frame, true))
        {
            ++probe->exchanges;
            if (hlink_receive(&probe->link, frame))
                ++probe->good_frames;
        }
    }
    else
        sleep_us(1000);
    watchdog_update();
}

static int command(probe_t *probe, uint16_t opcode, const uint8_t *args, uint8_t size)
{
    uint8_t request[35] = {(uint8_t)opcode, (uint8_t)(opcode >> 8), size};
    if (size > sizeof(request) - 3 || !check_power(probe))
        return -1;
    if (size)
        memcpy(request + 3, args, size);
    probe->command = opcode;
    probe->command_status = -1;
    probe->result_size = 0;
    if (!hlink_send(&probe->link, HLINK_CH_HCI_CMD, request, (uint16_t)(size + 3)))
        return -1;
    absolute_time_t deadline = make_timeout_time_ms(1300);
    while (probe->command_status < 0 && !time_reached(deadline))
        exchange(probe);
    if (probe->command_status < 0)
        printf("GCU-HCI no_command_reply opcode=0x%04x events=%u bad_events=%u tx_pending=%d peer_restarts=%lu\n",
               (unsigned)opcode, probe->hci_events, probe->bad_hci_events, hlink_tx_pending(&probe->link),
               (unsigned long)probe->link.stats.peer_restarts);
    return probe->command_status;
}

static bool print_result(probe_t *probe, uint16_t opcode)
{
    int status = command(probe, opcode, NULL, 0);
    printf("GCU-HCI opcode=0x%04x status=%d data=", (unsigned)opcode, status);
    for (uint8_t i = 0; i < probe->result_size; ++i)
        printf("%02x", (unsigned)probe->result[i]);
    puts("");
    return status == HCI_STATUS_OK;
}

static bool prepare_accept_list(probe_t *probe)
{
    int clear = command(probe, HCI_LE_CLEAR_FILTER_ACCEPT_LIST, NULL, 0);
    uint8_t peer[7] = {1};  // Random static address type.
    memcpy(peer + 1, probe->target, sizeof(probe->target));
    int add = clear == HCI_STATUS_OK ? command(probe, HCI_LE_ADD_TO_FILTER_ACCEPT_LIST,
                                                peer, sizeof(peer)) : -1;
    printf("GCU-HCI clear_accept_list_status=%d add_synthetic_target_status=%d\n", clear, add);
    return add == HCI_STATUS_OK;
}

static bool interval_probe(probe_t *probe, uint8_t units)
{
    // This scan can select only the freshly generated address in the volatile
    // accept list. No device is given that address and we cancel immediately.
    const uint8_t request[25] = {
        [0] = 16, [2] = 16, [4] = 1, [5] = 1,
        [13] = units, [15] = units, [19] = 200,
    };
    int status = command(probe, HCI_LE_CREATE_CONNECTION, request, sizeof(request));
    printf("GCU-HCI initiator_interval_us=%u status=%d\n", (unsigned)units * 1250, status);
    if (status < 0)
        return false;
    if (status != HCI_STATUS_OK)
        return true;
    int cancel = command(probe, HCI_LE_CREATE_CONNECTION_CANCEL, NULL, 0);
    printf("GCU-HCI cancel_status=%d\n", cancel);
    return cancel == HCI_STATUS_OK &&
        command(probe, HCI_RESET, NULL, 0) == HCI_STATUS_OK &&
        prepare_accept_list(probe);
}

static bool check_fragmented_packet(probe_t *probe)
{
    // A padded ping has the same two-frame shape as LE Create Connection.
    // It checks HLINK delivery without asking the controller to initiate.
    const uint8_t ping[28] = {HLINK_CTRL_PING};
    if (!check_power(probe) ||
        !hlink_send(&probe->link, HLINK_CH_CTRL, ping, sizeof(ping)))
        return false;
    absolute_time_t deadline = make_timeout_time_ms(450);
    while (hlink_tx_pending(&probe->link) && !time_reached(deadline))
        exchange(probe);
    bool drained = !hlink_tx_pending(&probe->link);
    printf("GCU-HCI fragmented_ping_acked=%d txq=%lu unacked=%u retransmits=%lu\n",
           drained, (unsigned long)probe->link.txq_used,
           (unsigned)((probe->link.seq_head - probe->link.seq_base) & 15u),
           (unsigned long)probe->link.stats.retransmits);
    return drained;
}

static void random_static_address(uint8_t address[6])
{
    uint64_t random = get_rand_64();
    for (unsigned i = 0; i < 6; ++i)
        address[i] = (uint8_t)(random >> (8u * i));
    address[5] |= 0xc0;
}

static bool peripheral_interval_probe(probe_t *probe, uint8_t units)
{
    uint16_t handle = probe->connection_handle;
    if (handle == HCI_NO_HANDLE || !check_power(probe))
        return false;
    const uint8_t update[] = {
        (uint8_t)handle, (uint8_t)(handle >> 8), units, 0, units, 0, 0, 0, 200, 0, 0, 0, 0, 0,
    };
    probe->connection_update_status = -1;
    int status = command(probe, HCI_LE_CONNECTION_UPDATE, update, sizeof(update));
    absolute_time_t deadline = make_timeout_time_ms(1300);
    while (status == HCI_STATUS_OK && probe->connection_handle == handle &&
           probe->connection_update_status < 0 && !time_reached(deadline))
        exchange(probe);
    printf("GCU-HCI peripheral_request_us=%u status=%d completion=%d active_interval_us=%u\n",
           (unsigned)units * 1250, status, probe->connection_update_status,
           (unsigned)probe->connection_interval * 1250);
    return status >= 0 && (status != HCI_STATUS_OK || probe->connection_update_status >= 0);
}

static void probe_peripheral(probe_t *probe)
{
    // An unpaired link for measuring standard BLE timing. Only this diagnostic
    // service is advertised. It exposes no GATT characteristic or HID identity.
    const uint8_t event_mask[] = {0x10, 0, 0, 0, 0, 0, 0, 0x20};
    const uint8_t le_event_mask[] = {0x05, 0, 0, 0, 0, 0, 0, 0};
    const uint8_t parameters[15] = {[0] = 0xa0, [2] = 0xa0, [5] = 1, [13] = 7};
    const uint8_t data[32] = {
        21, 2, 1, 0x06, 17, 0x07, 0x1e, 0xac, 0x23, 0x87, 0xb5, 0xd5,
        0x3d, 0x8c, 0x24, 0x46, 0xb6, 0x31, 0x68, 0x82, 0xfa, 0xb9,
    };
    uint8_t address[6];
    random_static_address(address);
    const uint8_t enable = 1;
    if (command(probe, HCI_SET_EVENT_MASK, event_mask, sizeof(event_mask)) != HCI_STATUS_OK ||
        command(probe, HCI_LE_SET_EVENT_MASK, le_event_mask, sizeof(le_event_mask)) != HCI_STATUS_OK ||
        command(probe, HCI_LE_SET_RANDOM_ADDRESS, address, sizeof(address)) != HCI_STATUS_OK ||
        command(probe, HCI_LE_SET_ADVERTISING_PARAMETERS, parameters, sizeof(parameters)) != HCI_STATUS_OK ||
        command(probe, HCI_LE_SET_ADVERTISING_DATA, data, sizeof(data)) != HCI_STATUS_OK ||
        command(probe, HCI_LE_SET_ADVERTISING_ENABLE, &enable, 1) != HCI_STATUS_OK)
    {
        puts("GCU-HCI peripheral_setup_failed");
        return;
    }
    puts("GCU-HCI peripheral_advertising uuid=b9fa8268-31b6-4624-8c3d-d5b58723ac1e");
    stdio_flush();
    absolute_time_t deadline = make_timeout_time_ms(9000);
    absolute_time_t power_check = make_timeout_time_ms(100);
    while (probe->connection_handle == HCI_NO_HANDLE && !time_reached(deadline))
    {
        if (time_reached(power_check))
        {
            if (!check_power(probe))
                return;
            power_check = make_timeout_time_ms(100);
        }
        exchange(probe);
    }
    uint16_t handle = probe->connection_handle;
    if (handle == HCI_NO_HANDLE)
    {
        puts("GCU-HCI peripheral_no_connection");
        const uint8_t disable = 0;
        command(probe, HCI_LE_SET_ADVERTISING_ENABLE, &disable, 1);
        return;
    }

    printf("GCU-HCI peripheral_initial_interval_us=%u\n", (unsigned)probe->connection_interval * 1250);
    if (peripheral_interval_probe(probe, 12) && peripheral_interval_probe(probe, 6) &&
        peripheral_interval_probe(probe, 4))
        peripheral_interval_probe(probe, 12);
    if (probe->connection_handle != HCI_NO_HANDLE)
    {
        const uint8_t disconnect[] = {(uint8_t)handle, (uint8_t)(handle >> 8), 0x13};
        command(probe, HCI_DISCONNECT, disconnect, sizeof(disconnect));
    }
}

static void probe_controller(probe_t *probe, uint32_t session_seed, radio_probe_mode_t mode)
{
    if (!check_power(probe))
    {
        puts("GCU-HCI aborted before Bluetooth start: external power not confirmed");
        return;
    }

    // Use a temporary diagnostic address instead of an enrolled identity.
    const uint8_t start[] = {HLINK_CTRL_START_RADIO, 0x02, 0, 0, 0,
                             (uint8_t)session_seed, (uint8_t)(session_seed >> 8)};
    hlink_send(&probe->link, HLINK_CH_CTRL, start, sizeof(start));
    absolute_time_t deadline = make_timeout_time_ms(900);
    while (probe->ready_status < 0 && !time_reached(deadline))
        exchange(probe);
    printf("GCU-HCI controller_start_status=%d\n", probe->ready_status);
    if (probe->ready_status != HCI_STATUS_OK)
        return;
    if (!print_result(probe, HCI_READ_LOCAL_VERSION))
        return;
    int reset_status = command(probe, HCI_RESET, NULL, 0);
    printf("GCU-HCI reset_status=%d\n", reset_status);
    if (reset_status != HCI_STATUS_OK)
        return;
    if (mode == RADIO_PROBE_PERIPHERAL)
    {
        probe_peripheral(probe);
        return;
    }
    random_static_address(probe->target);
    if (!prepare_accept_list(probe))
        return;

    print_result(probe, HCI_LE_READ_LOCAL_FEATURES);
    print_result(probe, HCI_LE_READ_SUPPORTED_STATES);
    if (check_fragmented_packet(probe) && interval_probe(probe, 12) &&
        interval_probe(probe, 6) && interval_probe(probe, 4))
        interval_probe(probe, 12);
}

uint16_t radio_probe(i2c_inst_t *bus, uint8_t address, bool (*power_source_valid)(void),
                     radio_probe_mode_t mode)
{
    static probe_t probe;
    memset(&probe, 0, sizeof(probe));
    probe.bus = bus;
    probe.address = address;
    probe.power_source_valid = power_source_valid;
    probe.ready_status = -1;
    probe.connection_handle = HCI_NO_HANDLE;
    if (!check_power(&probe))
    {
        puts("GCU-HCI aborted: expected power source not confirmed");
        return 0;
    }
    uint32_t base = time_us_32();
    uint8_t session = (uint8_t)base;
    hlink_init(&probe.link, probe.queue, sizeof(probe.queue), session ? session : 1, on_packet, &probe);
    const uint8_t hello[] = {HLINK_CTRL_HELLO, HLINK_PROTOCOL_VERSION};
    hlink_send(&probe.link, HLINK_CH_CTRL, hello, sizeof(hello));
    absolute_time_t deadline = make_timeout_time_ms(300);
    while (!probe.bridge && !time_reached(deadline))
        exchange(&probe);
    printf("GCU-HCI bridge=0x%04x exchanges=%u good_frames=%u\n",
           (unsigned)probe.bridge, probe.exchanges, probe.good_frames);
    if (probe.bridge != 0xb005)
        return 0;
    if (mode != RADIO_PROBE_BATTERY)
    {
        probe_controller(&probe, base, mode);
        return 0;
    }

    const uint8_t batmon[] = {HLINK_CTRL_BATMON, 1, BLUETOOTH_DRIVER_BATMON_ADC_GPIO};
    hlink_send(&probe.link, HLINK_CH_CTRL, batmon, sizeof(batmon));
    uint32_t started = time_us_32();
    deadline = make_timeout_time_ms(1800);
    absolute_time_t power_check = make_timeout_time_ms(100);
    while (!probe.battery_mv && !time_reached(deadline))
    {
        if (time_reached(power_check))
        {
            if (!check_power(&probe))
                return 0;
            power_check = make_timeout_time_ms(100);
        }
        exchange(&probe);
    }
    printf("GCU-HCI battery_before_bt_start_mv=%u wait_us=%lu exchanges=%u good_frames=%u fifo_nacks=%u tx_pending=%d\n",
           (unsigned)probe.battery_mv, (unsigned long)(time_us_32() - started),
           probe.exchanges, probe.good_frames, probe.full_fifo_nacks, hlink_tx_pending(&probe.link));
    return probe.battery_mv;
}
