#include "radio_probe.h"
#if GCU_STANDBY_HCI_CLASSIC_FEATURES
#include "classic_caps.h"
#endif

#include <stdio.h>
#include <string.h>

#include "board_config.h"
#include "drivers/bluetooth/hlink.h"
#include "hardware/regs/i2c.h"
#include "hardware/watchdog.h"
#include "pico/rand.h"
#include "pico/stdlib.h"
#if GCU_NS2_WAKE
#include "ns2_lib.h"
#endif

enum {
    HCI_INQUIRY = 0x0401,
    HCI_INQUIRY_CANCEL = 0x0402,
    HCI_CREATE_CONNECTION = 0x0405,
    HCI_DISCONNECT = 0x0406,
    HCI_CANCEL_CONNECTION = 0x0408,
    HCI_ACCEPT_CONNECTION = 0x0409,
    HCI_SET_EVENT_MASK = 0x0c01,
    HCI_RESET = 0x0c03,
    HCI_WRITE_PAGE_TIMEOUT = 0x0c18,
    HCI_READ_SCAN_ENABLE = 0x0c19,
    HCI_WRITE_SCAN_ENABLE = 0x0c1a,
    HCI_READ_LOCAL_VERSION = 0x1001,
    HCI_READ_LOCAL_SUPPORTED_COMMANDS = 0x1002,
    HCI_READ_LOCAL_SUPPORTED_FEATURES = 0x1003,
    HCI_READ_LOCAL_EXTENDED_FEATURES = 0x1004,
    HCI_READ_BD_ADDR = 0x1009,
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
    HCI_EVENT_INQUIRY_COMPLETE = 0x01,
    HCI_EVENT_CONNECTION_COMPLETE = 0x03,
    HCI_EVENT_CONNECTION_REQUEST = 0x04,
    HCI_EVENT_DISCONNECTION_COMPLETE = 0x05,
    HCI_EVENT_COMMAND_COMPLETE = 0x0e,
    HCI_EVENT_COMMAND_STATUS = 0x0f,
    HCI_EVENT_LE_META = 0x3e,
    HCI_LE_SUBEVENT_CONNECTION_COMPLETE = 0x01,
    HCI_LE_SUBEVENT_CONNECTION_UPDATE_COMPLETE = 0x03,
    HCI_STATUS_OK = 0,
    GCU_R4K_HCI_I2C_HZ = 1000000,
    HCI_NO_HANDLE = 0xffff,
    L2CAP_CLASSIC_SIGNAL = 1,
    L2CAP_ECHO_ID = 0x42,
    L2CAP_COMMAND_REJECT = 0x01,
    L2CAP_ECHO_REQUEST = 0x08,
    L2CAP_ECHO_RESPONSE = 0x09,
    L2CAP_ATT = 4,
    ATT_ERROR_RESPONSE = 0x01,
    ATT_EXCHANGE_MTU_REQUEST = 0x02,
    ATT_EXCHANGE_MTU_RESPONSE = 0x03,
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
    uint8_t result[64];
    uint8_t result_size;
    uint8_t target[6];
    uint16_t connection_handle;
    uint16_t connection_interval;
    int connection_update_status;
    int inquiry_complete_status;
    uint8_t classic_peer[6];
    bool classic_peer_configured;
    bool classic_request_received;
    uint16_t classic_handle;
    int classic_connection_status;
    uint8_t classic_echo_reply;
    bool le_mtu_reply;
    unsigned exchanges;
    unsigned good_frames;
    unsigned full_fifo_nacks;
    unsigned hci_events;
    unsigned bad_hci_events;
#if GCU_NS2_WAKE
    const uint8_t *wake_own_mac;
    const uint8_t *wake_host_mac;
    radio_wake_result_t *wake_result;
#endif
} probe_t;

static uint16_t get_le16(const uint8_t *bytes)
{
    return (uint16_t)(bytes[0] | bytes[1] << 8);
}

static void receive_connection_event(probe_t *probe, const uint8_t *data, uint16_t size)
{
    if (data[0] == HCI_EVENT_DISCONNECTION_COMPLETE && size == 6 && data[2] == HCI_STATUS_OK)
    {
        uint16_t handle = get_le16(data + 3);
        if (handle == probe->connection_handle)
        {
            probe->connection_handle = HCI_NO_HANDLE;
#if GCU_NS2_WAKE
            if (probe->wake_result)
                probe->wake_result->disconnect_reason = data[5];
#endif
            printf("GCU-HCI le_disconnect_reason=0x%02x\n", (unsigned)data[5]);
        }
        if (handle == probe->classic_handle)
            probe->classic_handle = HCI_NO_HANDLE;
    }
    else if (data[0] == HCI_EVENT_CONNECTION_REQUEST && size == 12 && data[11] == 1 &&
             probe->classic_peer_configured && memcmp(data + 2, probe->classic_peer, 6) == 0)
        probe->classic_request_received = true;
    else if (data[0] == HCI_EVENT_CONNECTION_COMPLETE && size == 13 &&
             probe->classic_peer_configured && memcmp(data + 5, probe->classic_peer, 6) == 0)
    {
        probe->classic_connection_status = data[2];
        if (data[2] == HCI_STATUS_OK && data[11] == 1)
            probe->classic_handle = get_le16(data + 3);
    }
    else if (data[0] == HCI_EVENT_LE_META && size >= 6)
    {
        uint16_t handle = get_le16(data + 4);
#if GCU_NS2_WAKE
        if (probe->wake_result && data[2] == HCI_LE_SUBEVENT_CONNECTION_COMPLETE && size == 21)
            probe->wake_result->connection_status = data[3];
#endif
        if (data[2] == HCI_LE_SUBEVENT_CONNECTION_COMPLETE && size == 21 &&
            data[3] == HCI_STATUS_OK && data[6] == 1)
        {
            probe->connection_handle = handle;
            probe->connection_interval = get_le16(data + 14);
#if GCU_NS2_WAKE
            if (probe->wake_result)
            {
                probe->wake_result->connected = true;
                probe->wake_result->connection_interval_units = probe->connection_interval;
            }
#endif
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
        probe->inquiry_complete_status = -1;
        probe->classic_handle = HCI_NO_HANDLE;
        probe->classic_connection_status = -1;
        probe->classic_peer_configured = false;
        probe->classic_request_received = false;
        probe->classic_echo_reply = 0;
        probe->le_mtu_reply = false;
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
    else if (channel == HLINK_CH_HCI_ACL && size >= 12 &&
             (get_le16(data) & 0x0fffu) == probe->classic_handle &&
             get_le16(data + 2) == size - 4 && get_le16(data + 4) == size - 8 &&
             get_le16(data + 6) == L2CAP_CLASSIC_SIGNAL && data[9] == L2CAP_ECHO_ID &&
             get_le16(data + 10) == size - 12)
    {
        if (data[8] == L2CAP_COMMAND_REJECT && size >= 14)
            probe->classic_echo_reply = data[8];
        else if (data[8] == L2CAP_ECHO_RESPONSE)
            probe->classic_echo_reply = data[8];
    }
    else if (channel == HLINK_CH_HCI_ACL && size >= 11 &&
             (get_le16(data) & 0x0fffu) == probe->connection_handle &&
             get_le16(data + 2) == size - 4 && get_le16(data + 4) == size - 8 &&
             get_le16(data + 6) == L2CAP_ATT &&
             ((size == 11 && data[8] == ATT_EXCHANGE_MTU_RESPONSE) ||
              (size == 13 && data[8] == ATT_ERROR_RESPONSE && data[9] == ATT_EXCHANGE_MTU_REQUEST)))
        probe->le_mtu_reply = true;
    else if (channel == HLINK_CH_HCI_EVT)
    {
        ++probe->hci_events;
        if (size < 2 || data[1] != size - 2)
        {
            ++probe->bad_hci_events;
            return true;
        }
        if (data[0] == HCI_EVENT_INQUIRY_COMPLETE && size == 3)
            probe->inquiry_complete_status = data[2];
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

static bool read_classic_peer(probe_t *probe)
{
    puts("GCU-HCI classic_peer_requested");
    stdio_flush();
    // The USB launcher may provide the lab Mac's address. Without it there
    // is no accepted peer. Consume only a fixed count of hexadecimal digits.
    absolute_time_t deadline = make_timeout_time_ms(750);
    for (unsigned digit = 0; digit < 12;)
    {
        if (time_reached(deadline))
            return false;
        int c = getchar_timeout_us(0);
        if (c < 0)
        {
            exchange(probe);
            continue;
        }
        unsigned value;
        if (c >= '0' && c <= '9') value = (unsigned)(c - '0');
        else if (c >= 'a' && c <= 'f') value = (unsigned)(c - 'a') + 10;
        else return false;
        unsigned byte = 5u - digit / 2u;
        probe->classic_peer[byte] = (uint8_t)((probe->classic_peer[byte] << 4) | value);
        ++digit;
    }
    return true;
}

static void disconnect_link(probe_t *probe, uint16_t handle)
{
    const uint8_t request[] = {(uint8_t)handle, (uint8_t)(handle >> 8), 0x13};
    command(probe, HCI_DISCONNECT, request, sizeof(request));
}

static bool end_ble_link(probe_t *probe, uint16_t le_handle)
{
    disconnect_link(probe, le_handle);
    absolute_time_t deadline = make_timeout_time_ms(350);
    while (probe->connection_handle == le_handle && !time_reached(deadline))
        exchange(probe);
    return probe->connection_handle == HCI_NO_HANDLE;
}

static uint8_t classic_echo(probe_t *probe, uint16_t classic_handle)
{
    // An L2CAP echo after the BLE link is gone exercises the remaining radio
    // path. An explicit peer command reject also proves a received response.
    const uint8_t echo[] = {
        (uint8_t)classic_handle, (uint8_t)((classic_handle >> 8) | 0x20), 8, 0,
        4, 0, L2CAP_CLASSIC_SIGNAL, 0, L2CAP_ECHO_REQUEST, L2CAP_ECHO_ID, 0, 0,
    };
    probe->classic_echo_reply = 0;
    absolute_time_t deadline = make_timeout_time_ms(700);
    if (hlink_send(&probe->link, HLINK_CH_HCI_ACL, echo, sizeof(echo)))
    {
        while (!probe->classic_echo_reply && probe->classic_handle == classic_handle && !time_reached(deadline))
            exchange(probe);
    }
    return probe->classic_echo_reply;
}

static bool probe_le_traffic(probe_t *probe, uint16_t le_handle, uint16_t classic_handle)
{
    // A standard minimum-MTU request exercises the LE ATT bearer without
    // asking for any service, user data or pairing on the Mac.
    const uint8_t request[] = {
        (uint8_t)le_handle, (uint8_t)(le_handle >> 8), 7, 0,
        3, 0, L2CAP_ATT, 0, ATT_EXCHANGE_MTU_REQUEST, 23, 0,
    };
    probe->le_mtu_reply = false;
    absolute_time_t deadline = make_timeout_time_ms(450);
    if (hlink_send(&probe->link, HLINK_CH_HCI_ACL, request, sizeof(request)))
    {
        while (!probe->le_mtu_reply && probe->connection_handle == le_handle &&
               probe->classic_handle == classic_handle && !time_reached(deadline))
            exchange(probe);
    }
    return probe->le_mtu_reply && probe->classic_handle == classic_handle;
}

static int await_classic_page(probe_t *probe)
{
    uint16_t le_state = probe->connection_handle;
    if (command(probe, HCI_READ_BD_ADDR, NULL, 0) != HCI_STATUS_OK || probe->result_size != 6)
        return -1;
    probe->classic_request_received = false;
    const uint8_t *bd = probe->result;
    printf("GCU-HCI classic_page_target=%02x-%02x-%02x-%02x-%02x-%02x\n",
           bd[5], bd[4], bd[3], bd[2], bd[1], bd[0]);
    stdio_flush();
    absolute_time_t deadline = make_timeout_time_ms(4000);
    absolute_time_t check_at = make_timeout_time_ms(100);
    while (!probe->classic_request_received && probe->connection_handle == le_state && !time_reached(deadline))
    {
        if (time_reached(check_at))
        {
            if (!check_power(probe))
                return -1;
            check_at = make_timeout_time_ms(100);
        }
        exchange(probe);
    }
    if (!probe->classic_request_received)
    {
        puts("GCU-HCI classic_page_request_not_received");
        return -1;
    }

    uint8_t response[7] = {[6] = 1};   // Remain a Classic peripheral.
    memcpy(response, probe->classic_peer, sizeof(probe->classic_peer));
    probe->classic_connection_status = -1;
    int accepted = command(probe, HCI_ACCEPT_CONNECTION, response, sizeof(response));
    deadline = make_timeout_time_ms(1200);
    while (accepted == HCI_STATUS_OK && probe->classic_connection_status < 0 && !time_reached(deadline))
        exchange(probe);
    return accepted;
}

static void probe_dual_acl(probe_t *probe)
{
    uint16_t le_handle = probe->connection_handle;
    if (!read_classic_peer(probe) || probe->connection_handle != le_handle)
        return;
    probe->classic_peer_configured = true;
    int accepted = await_classic_page(probe);
    uint16_t classic_handle = probe->classic_handle;
    bool two_links = classic_handle != HCI_NO_HANDLE && probe->connection_handle == le_handle;
    bool le_traffic = two_links && probe_le_traffic(probe, le_handle, classic_handle);
    bool le_update = false;
    if (two_links && !le_traffic)
    {
        uint8_t interval = probe->connection_interval == 24 ? 12 : 24;
        le_update = peripheral_interval_probe(probe, interval) && probe->connection_update_status == HCI_STATUS_OK &&
                    probe->connection_interval == interval && probe->classic_handle == classic_handle;
    }
    printf("GCU-HCI classic_accept_status=%d dual_links=%d ble_att_with_classic_link=%d ble_update_with_classic_link=%d\n",
           accepted, two_links, le_traffic, le_update);
    if (two_links && probe->connection_handle == le_handle && probe->classic_handle == classic_handle &&
        end_ble_link(probe, le_handle) && probe->classic_handle == classic_handle)
    {
        uint8_t echo = classic_echo(probe, classic_handle);
        printf("GCU-HCI ble_disconnected_before_classic_echo=1 classic_l2cap_reply=0x%02x classic_link_retained=%d\n",
               echo, probe->classic_handle == classic_handle);
    }
    // Give the central's asynchronous callback time to observe the established
    // link before closing it, especially when the echo completed immediately.
    absolute_time_t deadline = make_timeout_time_ms(350);
    while (probe->classic_handle != HCI_NO_HANDLE && !time_reached(deadline))
        exchange(probe);
    if (probe->classic_handle != HCI_NO_HANDLE)
        disconnect_link(probe, probe->classic_handle);
}

static int page_classic_peer(probe_t *probe)
{
    // Page only the local Mac address supplied over USB. Page timeout is in
    // 0.625 ms slots. The request has no cached clock offset.
    const uint8_t timeout[] = {0x40, 0x1f};
    if (command(probe, HCI_WRITE_PAGE_TIMEOUT, timeout, sizeof(timeout)) != HCI_STATUS_OK)
        return -1;
    uint8_t request[13] = {[6] = 0x18, [7] = 0xcc, [8] = 2, [12] = 1};
    memcpy(request, probe->classic_peer, sizeof(probe->classic_peer));
    probe->classic_connection_status = -1;
    int status = command(probe, HCI_CREATE_CONNECTION, request, sizeof(request));
    if (status != HCI_STATUS_OK)
        return -1;
    absolute_time_t deadline = make_timeout_time_ms(5300);
    absolute_time_t check_at = make_timeout_time_ms(100);
    while (probe->classic_connection_status < 0 && !time_reached(deadline))
    {
        if (time_reached(check_at))
        {
            if (!check_power(probe))
                return -1;
            check_at = make_timeout_time_ms(100);
        }
        exchange(probe);
    }
    if (probe->classic_connection_status < 0)
    {
        command(probe, HCI_CANCEL_CONNECTION, probe->classic_peer, sizeof(probe->classic_peer));
        return -1;
    }
    return probe->classic_connection_status;
}

static void probe_post_ble(probe_t *probe)
{
    uint16_t le_handle = probe->connection_handle;
    uint32_t restarts = probe->link.stats.peer_restarts;
    if (!read_classic_peer(probe) || probe->connection_handle != le_handle)
        return;
    // Confirm actual BLE traffic before taking it down. The Mac may still be
    // bringing up its host stack just after the first link-layer event.
    bool ble_ready = peripheral_interval_probe(probe, 12) && probe->connection_update_status == HCI_STATUS_OK &&
                     probe->connection_interval == 12;
    if (!ble_ready)
        ble_ready = probe_le_traffic(probe, le_handle, HCI_NO_HANDLE);
    if (!ble_ready || !end_ble_link(probe, le_handle) || probe->classic_handle != HCI_NO_HANDLE ||
        probe->link.stats.peer_restarts != restarts)
        return;
    const uint32_t ble_end = time_us_32();
    puts("GCU-HCI ble_ended_before_classic_page");
    stdio_flush();
    probe->classic_peer_configured = true;
    int outgoing = page_classic_peer(probe);
    printf("GCU-HCI post_ble_outgoing_status=%d\n", outgoing);
    if (probe->classic_handle == HCI_NO_HANDLE && outgoing > HCI_STATUS_OK)
    {
        // A host may decline pages from a fresh lab address. Exercise the
        // other direction separately, without reusing a prior Classic link.
        const uint8_t page_scan = 2;
        if (command(probe, HCI_WRITE_SCAN_ENABLE, &page_scan, 1) == HCI_STATUS_OK)
            await_classic_page(probe);
        const uint8_t disable_scan = 0;
        command(probe, HCI_WRITE_SCAN_ENABLE, &disable_scan, 1);
    }
    uint16_t classic_handle = probe->classic_handle;
    if (classic_handle == HCI_NO_HANDLE || probe->connection_handle != HCI_NO_HANDLE)
        return;
    const uint32_t classic_us = time_us_32() - ble_end;
    uint8_t echo = classic_echo(probe, classic_handle);
    printf("GCU-HCI post_ble_classic_direction=%s ready_us=%lu peer_reply_us=%lu echo=0x%02x radio_restarts=%lu\n",
           outgoing == HCI_STATUS_OK ? "outgoing" : "incoming", (unsigned long)classic_us,
           (unsigned long)(time_us_32() - ble_end),
           echo, (unsigned long)(probe->link.stats.peer_restarts - restarts));
    absolute_time_t deadline = make_timeout_time_ms(350);
    while (probe->classic_handle != HCI_NO_HANDLE && !time_reached(deadline))
        exchange(probe);
    if (probe->classic_handle != HCI_NO_HANDLE)
        disconnect_link(probe, probe->classic_handle);
}

static bool probe_classic_inquiry(probe_t *probe, uint16_t handle)
{
    const uint8_t inquiry[] = {0x33, 0x8b, 0x9e, 4, 0};  // General inquiry, 5.12 s, no response limit.
    probe->inquiry_complete_status = -1;
    int inquiry_status = command(probe, HCI_INQUIRY, inquiry, sizeof(inquiry));
    printf("GCU-HCI classic_inquiry_command_status=%d\n", inquiry_status);
    if (inquiry_status != HCI_STATUS_OK)
        return false;

    // A changed interval requires a live over-the-air exchange with the Mac.
    // Only count it as coexistence if it completes before the inquiry ends.
    bool ble_update = peripheral_interval_probe(probe, 24) &&
                      probe->connection_update_status == HCI_STATUS_OK &&
                      probe->connection_interval == 24 && probe->inquiry_complete_status < 0;
    absolute_time_t deadline = make_timeout_time_ms(5300);
    absolute_time_t check_at = make_timeout_time_ms(100);
    while (probe->inquiry_complete_status < 0 && probe->connection_handle == handle && !time_reached(deadline))
    {
        if (time_reached(check_at))
        {
            if (!check_power(probe))
                return false;
            check_at = make_timeout_time_ms(100);
        }
        exchange(probe);
    }
    if (probe->inquiry_complete_status < 0)
        command(probe, HCI_INQUIRY_CANCEL, NULL, 0);
    printf("GCU-HCI classic_inquiry_completion=%d ble_update_during_inquiry=%d link_retained=%d\n",
           probe->inquiry_complete_status, ble_update, probe->connection_handle == handle);
    return probe->connection_handle == handle;
}

static void probe_coexistence(probe_t *probe)
{
    uint16_t handle = probe->connection_handle;
    // Establish a link with a measured baseline before introducing Classic traffic.
    if (!peripheral_interval_probe(probe, 12) || probe->connection_update_status != HCI_STATUS_OK)
        return;
    if (GCU_STANDBY_HCI_LONG_INQUIRY && !probe_classic_inquiry(probe, handle))
        return;
    // Enable the ability to receive a Classic page, without making the device
    // discoverable or initiating pairing. The synthetic address is bench-only.
    const uint8_t page_scan = 2;
    int page_status = command(probe, HCI_WRITE_SCAN_ENABLE, &page_scan, 1);
    int read_status = command(probe, HCI_READ_SCAN_ENABLE, NULL, 0);
    bool page_enabled = page_status == HCI_STATUS_OK && read_status == HCI_STATUS_OK &&
                        probe->result_size == 1 && probe->result[0] == page_scan;
    uint8_t interval = probe->connection_interval == 12 ? 24 : 12;
    bool ble_confirmed = peripheral_interval_probe(probe, interval) &&
                         probe->connection_update_status == HCI_STATUS_OK &&
                         probe->connection_interval == interval;
    if (page_enabled && probe->connection_handle == handle)
        probe_dual_acl(probe);
    const uint8_t disable_scan = 0;
    int disable_status = command(probe, HCI_WRITE_SCAN_ENABLE, &disable_scan, 1);
    printf("GCU-HCI classic_page_scan_status=%d page_scan_enabled=%d ble_update_with_page_scan=%d disable_status=%d\n",
           page_status, page_enabled, ble_confirmed, disable_status);
}

static void probe_peripheral(probe_t *probe, radio_probe_mode_t mode)
{
    // An unpaired link for measuring standard BLE timing. Only this diagnostic
    // service is advertised. It exposes no GATT characteristic or HID identity.
    const uint8_t event_mask[] = {mode == RADIO_PROBE_PERIPHERAL ? 0x10 : 0x1d, 0, 0, 0, 0, 0, 0, 0x20};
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
    if (mode == RADIO_PROBE_COEXISTENCE)
        probe_coexistence(probe);
    else if (mode == RADIO_PROBE_POST_BLE)
        probe_post_ble(probe);
    else if (peripheral_interval_probe(probe, 12) && peripheral_interval_probe(probe, 6) &&
        peripheral_interval_probe(probe, 4))
        peripheral_interval_probe(probe, 12);
    if (probe->connection_handle != HCI_NO_HANDLE)
        disconnect_link(probe, handle);
}

#if GCU_NS2_WAKE
#ifndef GCU_NS2_WAKE_ADVERTISE_MS
#define GCU_NS2_WAKE_ADVERTISE_MS 9000
#endif

#if GCU_NS2_WAKE_ADVERTISE_MS < 1000 || GCU_NS2_WAKE_ADVERTISE_MS > 9000
#error "GCU_NS2_WAKE_ADVERTISE_MS must be within 1000..9000 ms"
#endif

#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
extern void gcu_poweron_wake_rgb_tick(void);
#endif

static void probe_ns2_wake(probe_t *probe)
{
    radio_wake_result_t *result = probe->wake_result;
    ns2_device_config_s cfg = {0};
    cfg.type = NS2_DEVTYPE_GC;
    cfg.transport = NS2_TRANSPORT_BLE;
    memcpy(cfg.device_mac, probe->wake_own_mac, 6);
    memcpy(cfg.host_mac, probe->wake_host_mac, 6);
    if (ns2_api_init(&cfg) != NS2_CONFIG_OK)
        return;
    uint8_t data[32] = {0};
    data[0] = ns2_api_get_advertisement(data + 1, true);
    if (data[0] != NS2_ADV_DATA_MAX_SIZE)
        return;
    // Public address comes from HLINK START_RADIO, not a synthetic random address.
    const uint8_t event_mask[] = {0x10, 0, 0, 0, 0, 0, 0, 0x20};
    const uint8_t le_event_mask[] = {0x05, 0, 0, 0, 0, 0, 0, 0};
    const uint8_t parameters[15] = {[0] = 0x30, [2] = 0x30, [13] = 7};
    const uint8_t enable = 1;
    if (command(probe, HCI_SET_EVENT_MASK, event_mask, sizeof(event_mask)) != HCI_STATUS_OK ||
        command(probe, HCI_LE_SET_EVENT_MASK, le_event_mask, sizeof(le_event_mask)) != HCI_STATUS_OK)
        return;
    result->advertising_parameters_status = command(probe, HCI_LE_SET_ADVERTISING_PARAMETERS,
                                                     parameters, sizeof(parameters));
    if (result->advertising_parameters_status != HCI_STATUS_OK)
        return;
    result->advertising_data_status = command(probe, HCI_LE_SET_ADVERTISING_DATA, data, sizeof(data));
    if (result->advertising_data_status != HCI_STATUS_OK)
        return;
    result->advertising_enable_status = command(probe, HCI_LE_SET_ADVERTISING_ENABLE, &enable, 1);
    if (result->advertising_enable_status != HCI_STATUS_OK)
        return;

    absolute_time_t deadline = make_timeout_time_ms(GCU_NS2_WAKE_ADVERTISE_MS);
    absolute_time_t power_check = make_timeout_time_ms(100);
    while (!time_reached(deadline))
    {
#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
        gcu_poweron_wake_rgb_tick();
#endif
        if (time_reached(power_check))
        {
            if (!check_power(probe))
            {
                result->power_interrupted = true;
                break;
            }
            power_check = make_timeout_time_ms(100);
        }
        exchange(probe);
    }
    if (probe->connection_handle != HCI_NO_HANDLE)
        disconnect_link(probe, probe->connection_handle);
    else
    {
        const uint8_t disable = 0;
        command(probe, HCI_LE_SET_ADVERTISING_ENABLE, &disable, 1);
    }
}
#endif

static void probe_controller(probe_t *probe, uint32_t session_seed, radio_probe_mode_t mode)
{
    if (!check_power(probe))
    {
        puts("GCU-HCI aborted before Bluetooth start: external power not confirmed");
        return;
    }

    // Use a temporary diagnostic address instead of an enrolled identity.
    uint8_t start[] = {HLINK_CTRL_START_RADIO, 0x02, 0, 0, 0,
                       (uint8_t)session_seed, (uint8_t)(session_seed >> 8)};
#if GCU_NS2_WAKE
    if (mode == RADIO_PROBE_NS2_WAKE)
        memcpy(start + 1, probe->wake_own_mac, 6);
#endif
    hlink_send(&probe->link, HLINK_CH_CTRL, start, sizeof(start));
    absolute_time_t deadline = make_timeout_time_ms(900);
    while (probe->ready_status < 0 && !time_reached(deadline))
        exchange(probe);
    printf("GCU-HCI controller_start_status=%d\n", probe->ready_status);
#if GCU_NS2_WAKE
    if (probe->wake_result)
        probe->wake_result->radio_start_status = probe->ready_status;
#endif
    if (probe->ready_status != HCI_STATUS_OK)
        return;
    if (!print_result(probe, HCI_READ_LOCAL_VERSION))
        return;
    int reset_status = command(probe, HCI_RESET, NULL, 0);
    printf("GCU-HCI reset_status=%d\n", reset_status);
    if (reset_status != HCI_STATUS_OK)
        return;
    if (mode == RADIO_PROBE_CLASSIC_FEATURES)
    {
        // Read-only standard HCI queries. Raw results must be interpreted
        // against the controller spec; they cannot prove the private ROM hooks.
#if GCU_STANDBY_HCI_CLASSIC_FEATURES
        bool commands_ok = print_result(probe, HCI_READ_LOCAL_SUPPORTED_COMMANDS);
        gcu_classic_commands_s commands = {0};
        commands_ok = commands_ok &&
                      gcu_classic_parse_commands(probe->result, probe->result_size, &commands);
        printf("GCU-HCI classic_commands_valid=%u truncated_page=%u cancel=%u csb_tx=%u csb_rx=%u sync_train_tx=%u sync_train_rx=%u\n",
               commands_ok, commands.truncated_page, commands.truncated_page_cancel,
               commands.csb_transmit, commands.csb_receive,
               commands.start_sync_train, commands.receive_sync_train);
#else
        print_result(probe, HCI_READ_LOCAL_SUPPORTED_COMMANDS);
#endif
        print_result(probe, HCI_READ_LOCAL_SUPPORTED_FEATURES);
        const uint8_t page_zero = 0;
        int status = command(probe, HCI_READ_LOCAL_EXTENDED_FEATURES, &page_zero, 1);
        printf("GCU-HCI opcode=0x%04x status=%d data=", HCI_READ_LOCAL_EXTENDED_FEATURES, status);
        for (uint8_t i = 0; i < probe->result_size; ++i)
            printf("%02x", (unsigned)probe->result[i]);
        puts("");
#if GCU_STANDBY_HCI_CLASSIC_FEATURES
        // Page 2 reports Connectionless Broadcast capabilities. Page 0 alone
        // cannot say whether the radio exposes those standard operations.
        if (status == HCI_STATUS_OK && probe->result_size == 10 &&
            probe->result[0] == 0 && probe->result[1] >= 2)
        {
            const uint8_t page_two = 2;
            status = command(probe, HCI_READ_LOCAL_EXTENDED_FEATURES, &page_two, 1);
            printf("GCU-HCI extended_page2_status=%d data=", status);
            for (uint8_t i = 0; i < probe->result_size; ++i)
                printf("%02x", (unsigned)probe->result[i]);
            puts("");
            gcu_classic_page2_s features = {0};
            const bool valid = status == HCI_STATUS_OK &&
                               gcu_classic_parse_page2(probe->result, probe->result_size, &features);
            printf("GCU-HCI classic_page2_valid=%u csb_master=%u csb_slave=%u sync_train_master=%u sync_scan_slave=%u\n",
                   valid, features.csb_master, features.csb_slave,
                   features.sync_train_master, features.sync_scan_slave);
        }
        else
            puts("GCU-HCI classic_page2_valid=0 reason=not_advertised_or_incomplete");
#endif
        return;
    }
#if GCU_NS2_WAKE
    if (mode == RADIO_PROBE_NS2_WAKE)
    {
        if (command(probe, HCI_READ_BD_ADDR, NULL, 0) != HCI_STATUS_OK || probe->result_size != 6)
            return;
        bool match = true;
        for (unsigned i = 0; i < 6; ++i)
            match &= probe->result[5 - i] == probe->wake_own_mac[i];
        probe->wake_result->radio_identity_matches = match;
        if (!match)
            return;
        probe_ns2_wake(probe);
        return;
    }
#endif
    if (mode == RADIO_PROBE_PERIPHERAL || mode == RADIO_PROBE_COEXISTENCE || mode == RADIO_PROBE_POST_BLE)
    {
        probe_peripheral(probe, mode);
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
    probe.inquiry_complete_status = -1;
    probe.classic_handle = HCI_NO_HANDLE;
    probe.classic_connection_status = -1;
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

#if GCU_NS2_WAKE
bool radio_probe_ns2_wake(i2c_inst_t *bus, uint8_t address, bool (*power_source_valid)(void),
                          const uint8_t own_mac[6], const uint8_t host_mac[6],
                          radio_wake_result_t *result)
{
    if (!own_mac || !host_mac || !result)
        return false;
    memset(result, 0, sizeof(*result));
    result->radio_start_status = -1;
    result->advertising_parameters_status = -1;
    result->advertising_data_status = -1;
    result->advertising_enable_status = -1;
    result->connection_status = -1;
    static probe_t probe;
    memset(&probe, 0, sizeof(probe));
    probe.bus = bus;
    probe.address = address;
    probe.power_source_valid = power_source_valid;
    probe.ready_status = -1;
    probe.connection_handle = HCI_NO_HANDLE;
    probe.classic_handle = HCI_NO_HANDLE;
    probe.wake_own_mac = own_mac;
    probe.wake_host_mac = host_mac;
    probe.wake_result = result;
    if (!check_power(&probe))
        return false;
    uint32_t seed = time_us_32();
    uint8_t session = (uint8_t)seed;
    hlink_init(&probe.link, probe.queue, sizeof(probe.queue), session ? session : 1, on_packet, &probe);
    const uint8_t hello[] = {HLINK_CTRL_HELLO, HLINK_PROTOCOL_VERSION};
    hlink_send(&probe.link, HLINK_CH_CTRL, hello, sizeof(hello));
    absolute_time_t deadline = make_timeout_time_ms(300);
    while (!probe.bridge && !time_reached(deadline))
        exchange(&probe);
    if (probe.bridge == 0xb005)
        probe_controller(&probe, seed, RADIO_PROBE_NS2_WAKE);
    result->hci_events = probe.hci_events;
    result->good_frames = probe.good_frames;
    return result->advertising_enable_status == HCI_STATUS_OK;
}
#endif
