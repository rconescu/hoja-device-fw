#include "radio_probe.h"

#include <stdio.h>
#include <string.h>

#include "board_config.h"
#include "drivers/bluetooth/hlink.h"
#include "hardware/regs/i2c.h"
#include "hardware/watchdog.h"
#include "pico/stdlib.h"

enum {
    HCI_RESET = 0x0c03,
    HCI_READ_LOCAL_VERSION = 0x1001,
    HCI_LE_READ_LOCAL_FEATURES = 0x2003,
    HCI_LE_CREATE_CONNECTION = 0x200d,
    HCI_LE_CREATE_CONNECTION_CANCEL = 0x200e,
    HCI_LE_CLEAR_FILTER_ACCEPT_LIST = 0x2010,
    HCI_LE_READ_SUPPORTED_STATES = 0x201c,
    HCI_EVENT_COMMAND_COMPLETE = 0x0e,
    HCI_EVENT_COMMAND_STATUS = 0x0f,
    HCI_STATUS_OK = 0,
    GCU_R4K_HCI_I2C_HZ = 1000000,
};

typedef struct
{
    hlink_s link;
    uint8_t queue[256];
    i2c_inst_t *bus;
    uint8_t address;
    bool (*has_external_power)(void);
    uint16_t bridge;
    uint16_t battery_mv;
    int ready_status;
    uint16_t command;
    int command_status;
    uint8_t result[16];
    uint8_t result_size;
    unsigned exchanges;
    unsigned good_frames;
    unsigned full_fifo_nacks;
    unsigned hci_events;
    unsigned bad_hci_events;
} probe_t;

static bool check_power(probe_t *probe)
{
    // Switch targets only with a fresh RP2040 master state. The charger read
    // is separate from the ESP32's frames on this shared bus.
    i2c_init(probe->bus, 100000);
    bool powered = probe->has_external_power();
    if (!powered)
    {
        sleep_ms(2);
        i2c_init(probe->bus, 100000);
        powered = probe->has_external_power();
    }
    i2c_init(probe->bus, GCU_R4K_HCI_I2C_HZ);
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

static void receive_frame(probe_t *probe)
{
    uint8_t frame[HLINK_FRAME_SIZE];
    sleep_us(100);
    if (i2c_read_timeout_us(probe->bus, probe->address, frame, sizeof(frame), false, 10000) != sizeof(frame))
        return;
    absolute_time_t deadline = make_timeout_time_us(2000);
    while (i2c_get_hw(probe->bus)->status & I2C_IC_STATUS_MST_ACTIVITY_BITS)
    {
        if (time_reached(deadline)) return;
        tight_loop_contents();
    }
    (void)i2c_get_hw(probe->bus)->clr_stop_det;
    ++probe->exchanges;
    if (hlink_receive(&probe->link, frame))
        ++probe->good_frames;
}

static void exchange(probe_t *probe)
{
    uint8_t frame[HLINK_FRAME_SIZE];
    hlink_build(&probe->link, frame);
    int written = i2c_write_timeout_us(probe->bus, probe->address, frame, sizeof(frame), false, 10000);
    // The ESP32 retains byte 32 when its slave FIFO NACKs that last byte.
    // Match the production bridge and still fetch the response in that case.
    if (written == HLINK_FRAME_SIZE || written == HLINK_FRAME_SIZE - 1)
    {
        if (written == HLINK_FRAME_SIZE - 1)
            ++probe->full_fifo_nacks;
        receive_frame(probe);
        // The slave preloads its transmit FIFO. Drain its updated ACK
        // before changing an outgoing fragmented packet's frame sequence.
        if (probe->link.seq_base != probe->link.seq_next)
            receive_frame(probe);
    }
    watchdog_update();
}

static int command(probe_t *probe, uint16_t opcode, const uint8_t *args, uint8_t size)
{
    uint8_t request[28] = {(uint8_t)opcode, (uint8_t)(opcode >> 8), size};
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

static bool interval_probe(probe_t *probe, uint8_t units)
{
    // Legacy initiator timing, filter policy = accept-list only. We first
    // clear that volatile list so the command cannot select any peer.
    uint8_t request[25] = {
        [0] = 16, [2] = 16, [4] = 1, [13] = units, [15] = units, [19] = 200,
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
        command(probe, HCI_LE_CLEAR_FILTER_ACCEPT_LIST, NULL, 0) == HCI_STATUS_OK;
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

static void probe_controller(probe_t *probe, uint32_t session_seed)
{
    if (!check_power(probe))
    {
        puts("GCU-HCI aborted before Bluetooth start: external power not confirmed");
        return;
    }

    // A temporary local address. The RF controller never bonds, advertises,
    // or looks for any peer other than members of the cleared accept list.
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
    int accept_list_status = command(probe, HCI_LE_CLEAR_FILTER_ACCEPT_LIST, NULL, 0);
    printf("GCU-HCI clear_accept_list_status=%d\n", accept_list_status);
    if (accept_list_status != HCI_STATUS_OK)
        return;

    print_result(probe, HCI_LE_READ_LOCAL_FEATURES);
    print_result(probe, HCI_LE_READ_SUPPORTED_STATES);
    if (check_fragmented_packet(probe) && interval_probe(probe, 12) &&
        interval_probe(probe, 6) && interval_probe(probe, 4))
        interval_probe(probe, 12);
}

uint16_t radio_probe(i2c_inst_t *bus, uint8_t address, bool (*has_external_power)(void),
                     bool probe_bluetooth)
{
    static probe_t probe;
    memset(&probe, 0, sizeof(probe));
    probe.bus = bus;
    probe.address = address;
    probe.has_external_power = has_external_power;
    probe.ready_status = -1;
    if (!check_power(&probe))
    {
        puts("GCU-HCI aborted: external power not confirmed");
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
    if (probe_bluetooth)
    {
        probe_controller(&probe, base);
        return 0;
    }

    const uint8_t batmon[] = {HLINK_CTRL_BATMON, 1, BLUETOOTH_DRIVER_BATMON_ADC_GPIO};
    hlink_send(&probe.link, HLINK_CH_CTRL, batmon, sizeof(batmon));
    uint32_t started = time_us_32();
    deadline = make_timeout_time_ms(1800);
    while (!probe.battery_mv && !time_reached(deadline))
        exchange(&probe);
    printf("GCU-HCI battery_before_bt_start_mv=%u wait_us=%lu exchanges=%u good_frames=%u fifo_nacks=%u tx_pending=%d\n",
           (unsigned)probe.battery_mv, (unsigned long)(time_us_32() - started),
           probe.exchanges, probe.good_frames, probe.full_fifo_nacks, hlink_tx_pending(&probe.link));
    return probe.battery_mv;
}
