// Application-level page cancellation regression, linked against the exact
// FLOSS submodule. Keeps GCU-specific tests out of the upstream checkout.
#include <string.h>
#include "test_common.h"
#include "floss/floss_buf.h"
#include "hal/record_hal.h"
#include "utilities/console_hosts.h"

// This scenario supplies its host table in memory. No flash writes are used.
const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    (void)id;
    if (len) *len = 0;
    return NULL;
}

bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    (void)id;
    (void)parts;
    (void)count;
    return false;
}

static floss_hid_config_t config;
static unsigned failures;
static unsigned connected_count;
static floss_addr_t connected_host;
static unsigned durable_pair_count;
static unsigned failed_pair_count;
static uint8_t pair_failure_status;
static unsigned gap_disconnect_count;
static unsigned hid_disconnect_count;
static uint8_t gap_disconnect_reason;
static uint8_t hid_disconnect_reason;
static uint16_t gap_disconnect_handle;
static unsigned control_count;
static uint8_t control_op;
static bool bond_at_control, link_at_control;
#if defined(GCU_FLOSS_GRIP_CHANNEL_TRACE)
static unsigned channel_close_count;
static bool first_channel_control;
static bool first_channel_local;
static uint16_t first_channel_handle;
static uint16_t first_channel_status;

static void on_channel_close(bool control, bool local_teardown,
                             uint16_t handle, uint16_t close_status)
{
    if (!channel_close_count)
    {
        first_channel_control = control;
        first_channel_local = local_teardown;
        first_channel_handle = handle;
        first_channel_status = close_status;
    }
    ++channel_close_count;
}
#endif

static void on_gap_event(const floss_gap_evt_t *evt, void *user)
{
    (void)user;
    if (evt->type == FLOSS_GAP_EVT_PAIRING_COMPLETE)
        ++durable_pair_count;
    else if (evt->type == FLOSS_GAP_EVT_PAIRING_FAILED)
    {
        ++failed_pair_count;
        pair_failure_status = evt->status;
    }
    else if (evt->type == FLOSS_GAP_EVT_DISCONNECTED)
    {
        ++gap_disconnect_count;
        gap_disconnect_reason = evt->status;
        gap_disconnect_handle = evt->handle;
    }
}

static void on_connected(const floss_addr_t *host)
{
    connected_host = *host;
    ++connected_count;
}

static void on_connect_failed(uint8_t reason, uint16_t channel_status)
{
    (void)reason;
    (void)channel_status;
    ++failures;
}

static void on_disconnected(uint8_t reason)
{
    ++hid_disconnect_count;
    hid_disconnect_reason = reason;
}

static void on_control(uint8_t op)
{
    ++control_count;
    control_op = op;
    bond_at_control = floss_gap_bond_find(&floss_tc_host) != NULL;
    link_at_control = floss_hid_connected();
}

static const floss_hid_callbacks_t callbacks = {
    .on_connected = on_connected,
    .on_connect_failed = on_connect_failed,
    .on_disconnected = on_disconnected,
    .on_control = on_control,
#if defined(GCU_FLOSS_GRIP_CHANNEL_TRACE)
    .on_channel_close = on_channel_close,
#endif
};

static bool ready(void *unused)
{
    (void)unused;
    return floss_hci_ready();
}

static bool send_ready(void *unused)
{
    (void)unused;
    return floss_hid_can_send_now();
}

static void start(floss_transport_t *transport)
{
    failures = 0;
    connected_count = 0;
    durable_pair_count = 0;
    failed_pair_count = 0;
    pair_failure_status = 0;
    gap_disconnect_count = 0;
    hid_disconnect_count = 0;
    gap_disconnect_reason = 0;
    hid_disconnect_reason = 0;
    gap_disconnect_handle = 0;
    control_count = 0;
    control_op = 0;
    bond_at_control = link_at_control = false;
#if defined(GCU_FLOSS_GRIP_CHANNEL_TRACE)
    channel_close_count = 0;
    first_channel_control = false;
    first_channel_local = false;
    first_channel_handle = 0;
    first_channel_status = 0;
#endif
    memset(&connected_host, 0, sizeof connected_host);
    floss_tc_hid_config(&config, 0);
    config.auto_reconnect = false;
    floss_init_t init = {.transport = transport, .chipset = NULL};
    ASSERT_EQ(floss_init(&init), FLOSS_OK);
    ASSERT_EQ(floss_gap_add_listener(on_gap_event, NULL), FLOSS_OK);
    ASSERT_EQ(floss_hid_init(&config, &callbacks), FLOSS_OK);
    ASSERT_EQ(floss_start(), FLOSS_OK);
    ASSERT_TRUE(floss_sim_pump_until(ready, NULL, 5000));
    floss_sim_pump(20);
}

TEST(cancel_first_page_before_calling_second_host)
{
    start(floss_tc_sim_init(NULL));

    floss_addr_t first = floss_tc_host;
    floss_addr_t second = floss_tc_host;
    first.b[0] ^= 0x10;
    second.b[0] ^= 0x20;
    floss_sim_peer_add(&first, FLOSS_TC_HOST_COD);
    floss_sim_peer_add(&second, FLOSS_TC_HOST_COD);
    floss_sim_peer_set_present(&first, false);
    floss_sim_peer_set_present(&second, false);

    ASSERT_EQ(floss_hid_connect(&first), FLOSS_OK);
    // The 5.12-second page has timed out and FLOSS is retrying. The GCU's
    // seven-second budget cancels here, before FLOSS's later retries finish.
    floss_sim_pump_us(7000000);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_CONNECTING);
    ASSERT_EQ(floss_hid_disconnect(), FLOSS_OK);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_IDLE);
    floss_sim_pump_us(250000);

    ASSERT_EQ(floss_hid_connect(&second), FLOSS_OK);
    const floss_sim_cmd_t *cmd = floss_sim_cmd_last(FLOSS_HCI_CREATE_CONNECTION);
    ASSERT_NOT_NULL(cmd);
    ASSERT_MEM_EQ(cmd->params, second.b, sizeof(second.b));
    ASSERT_EQ(floss_hid_disconnect(), FLOSS_OK);
    floss_sim_pump_us(40000000);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_IDLE);
    ASSERT_EQ(failures, 0); // The canceled first page cannot fail the next call.
    floss_tc_assert_sim_clean();
}

TEST(cancel_absent_host_then_connect_saved_host)
{
    start(floss_tc_sim_init(NULL));
    floss_sim_chan_t *control, *interrupt;
    (void)floss_tc_hid_session(&control, &interrupt);
    ASSERT_TRUE(floss_hid_connected());
    ASSERT_EQ(floss_hid_disconnect(), FLOSS_OK);
    floss_sim_pump_us(2000000);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_IDLE);

    floss_addr_t absent = floss_tc_host;
    absent.b[0] ^= 0x10;
    floss_sim_peer_add(&absent, FLOSS_TC_HOST_COD);
    floss_sim_peer_set_present(&absent, false);
    ASSERT_EQ(floss_hid_connect(&absent), FLOSS_OK);
    floss_sim_pump_us(7000000);
    ASSERT_EQ(floss_hid_disconnect(), FLOSS_OK);
    floss_sim_pump_us(250000);

    ASSERT_EQ(floss_hid_connect(&floss_tc_host), FLOSS_OK);
    ASSERT_TRUE(floss_tc_wait_hid_connected(5000));
    const floss_sim_link_t *link = floss_sim_link_by_addr(&floss_tc_host);
    ASSERT_NOT_NULL(link);
    ASSERT_TRUE(link->stack_initiated);
    ASSERT_EQ(failures, 0);
    floss_tc_assert_sim_clean();
}

TEST(inbound_host_during_outbound_page_reports_actual_peer)
{
    start(floss_tc_sim_init(NULL));
    floss_addr_t absent = floss_tc_host;
    absent.b[0] ^= 0x20;
    floss_sim_peer_add(&absent, FLOSS_TC_HOST_COD);
    floss_sim_peer_set_present(&absent, false);
    ASSERT_EQ(floss_hid_connect(&absent), FLOSS_OK);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_CONNECTING);

    // Another bonded host may page us while the attempted host is absent.
    // The HAL must receive the address of the real HID peer, not the page target.
    floss_sim_chan_t *control, *interrupt;
    (void)floss_tc_hid_session(&control, &interrupt);
    ASSERT_TRUE(floss_hid_connected());
    ASSERT_EQ(connected_count, 1);
    ASSERT_MEM_EQ(connected_host.b, floss_tc_host.b, sizeof connected_host.b);
    const floss_bond_t *bond = floss_gap_bond_find(&connected_host);
    ASSERT_NOT_NULL(bond);
    console_hosts_s hosts = {.count = 1, .selected = CONSOLE_HOSTS_AUTO};
    hosts.hosts[0].console_type = CONSOLE_TYPE_SWITCH_1;
    hosts.hosts[0].confirmation = CONSOLE_CONFIRM_OWNER;
    uint8_t actual_mac[6], actual_key[16], legacy_mac[6], legacy_key[16];
    for (unsigned i = 0; i < 6; ++i) {
        actual_mac[i] = connected_host.b[5u - i];
        legacy_mac[i] = absent.b[5u - i];
    }
    for (unsigned i = 0; i < 16; ++i) {
        actual_key[i] = bond->key.key[15u - i];
        legacy_key[i] = 0x55;
    }
    memcpy(hosts.hosts[0].host_mac, actual_mac, 6);
    memcpy(hosts.hosts[0].link_key, actual_key, 16);
    console_host_s matched;
    ASSERT_TRUE(console_hosts_match_connected(&hosts, legacy_mac, legacy_key,
                                               actual_mac, actual_key, &matched));
    ASSERT_MEM_EQ(matched.host_mac, actual_mac, 6);
    ASSERT_FALSE(console_hosts_match_connected(&hosts, legacy_mac, legacy_key,
                                                actual_mac, legacy_key, &matched));
    ASSERT_EQ(failures, 0);
    floss_tc_assert_sim_clean();
}

TEST(shared_buffer_exhaustion_after_send_preflight)
{
    start(floss_tc_sim_init(NULL));
    floss_sim_chan_t *control, *interrupt;
    (void)floss_tc_hid_session(&control, &interrupt);
    ASSERT_TRUE(floss_sim_pump_until(send_ready, NULL, 500));

    floss_buf_t *held[256];
    unsigned n = 0;
    while (n < sizeof held / sizeof held[0] &&
           (held[n] = floss_buf_alloc()) != NULL)
        ++n;
    ASSERT_TRUE(n > 0);
    ASSERT_EQ(floss_buf_free_count(), 0);
    const uint8_t input[] = {0x12, 0x34};
    ASSERT_TRUE(floss_hid_can_send_now());
    ASSERT_EQ(floss_hid_send_input_now(1, input, sizeof input), FLOSS_ERR_BUSY);
    for (unsigned i = 0; i < n; ++i)
        floss_buf_free(held[i]);
    ASSERT_TRUE(floss_hid_can_send_now());
    ASSERT_EQ(floss_hid_send_input_now(1, input, sizeof input), FLOSS_OK);
    floss_sim_pump(20);
    floss_tc_assert_sim_clean();
}

static void assert_remote_disconnect_reason(uint8_t reason)
{
    start(floss_tc_sim_init(NULL));
    floss_sim_chan_t *control, *interrupt;
    uint16_t handle = floss_tc_hid_session(&control, &interrupt);
    ASSERT_TRUE(floss_hid_connected());
    ASSERT_NOT_NULL(floss_gap_bond_find(&floss_tc_host));

    ASSERT_EQ(floss_sim_remote_disconnect(handle, reason), FLOSS_OK);
    floss_sim_pump(20);
    ASSERT_EQ(gap_disconnect_count, 1);
    ASSERT_EQ(gap_disconnect_reason, reason);
    ASSERT_EQ(gap_disconnect_handle, handle);
    ASSERT_EQ(hid_disconnect_count, 1);
    ASSERT_EQ(hid_disconnect_reason, reason);
#if defined(GCU_FLOSS_GRIP_CHANNEL_TRACE)
    ASSERT_TRUE(channel_close_count >= 1);
    ASSERT_EQ(first_channel_status, reason);
#endif
    ASSERT_FALSE(floss_hid_connected());
    ASSERT_NOT_NULL(floss_gap_bond_find(&floss_tc_host));
    floss_tc_assert_sim_clean();
}

TEST(remote_user_disconnect_reason_reaches_hid_and_gap)
{
    assert_remote_disconnect_reason(FLOSS_HCI_ERR_REMOTE_USER_TERMINATED);
}

TEST(remote_power_off_reason_reaches_hid_and_gap)
{
    assert_remote_disconnect_reason(FLOSS_HCI_ERR_REMOTE_POWER_OFF);
}

TEST(link_timeout_reason_reaches_hid_and_gap)
{
    assert_remote_disconnect_reason(FLOSS_HCI_ERR_CONN_TIMEOUT);
}

TEST(remote_hid_channel_close_eventually_reports_a_link_reason)
{
    start(floss_tc_sim_init(NULL));
    floss_sim_chan_t *control, *interrupt;
    uint16_t handle = floss_tc_hid_session(&control, &interrupt);
    ASSERT_TRUE(floss_hid_connected());
    ASSERT_EQ(floss_sim_l2cap_disconnect(interrupt), FLOSS_OK);
    floss_sim_pump_us(1500000);
#if defined(GCU_FLOSS_GRIP_CHANNEL_TRACE)
    ASSERT_TRUE(channel_close_count >= 1);
    ASSERT_FALSE(first_channel_control); // interrupt PSM closed first
    ASSERT_FALSE(first_channel_local);   // FLOSS had not begun local teardown
    ASSERT_EQ(first_channel_handle, handle);
    ASSERT_EQ(first_channel_status, FLOSS_L2CAP_STATUS_REMOTE_CLOSED);
#endif
    ASSERT_EQ(gap_disconnect_count, 1);
    ASSERT_EQ(gap_disconnect_handle, handle);
    ASSERT_EQ(hid_disconnect_count, 1);
    // FLOSS finishes a peer-closed HID channel by dropping the ACL itself.
    // The resulting HCI reason is local-host termination, not remote-user.
    ASSERT_EQ(gap_disconnect_reason, FLOSS_HCI_ERR_LOCAL_HOST_TERMINATED);
    ASSERT_EQ(hid_disconnect_reason, gap_disconnect_reason);
    ASSERT_NOT_NULL(floss_gap_bond_find(&floss_tc_host));
    floss_tc_assert_sim_clean();
}

TEST(host_virtual_cable_unplug_reaches_control_before_local_close)
{
    start(floss_tc_sim_init(NULL));
    floss_sim_chan_t *control, *interrupt;
    uint16_t handle = floss_tc_hid_session(&control, &interrupt);
    ASSERT_TRUE(floss_hid_connected());
    ASSERT_NOT_NULL(floss_gap_bond_find(&floss_tc_host));
    // HIDP HID_CONTROL transaction (0x1) and virtual cable unplug (0x5).
    const uint8_t unplug = 0x15;
    ASSERT_EQ(floss_sim_l2cap_send(control, &unplug, 1), FLOSS_OK);
    floss_sim_pump_us(1500000);
    ASSERT_EQ(control_count, 1);
    ASSERT_EQ(control_op, FLOSS_HID_CTRL_VIRTUAL_CABLE_UNPLUG);
    ASSERT_FALSE(bond_at_control);
    ASSERT_TRUE(link_at_control);
    ASSERT_EQ(gap_disconnect_count, 1);
    ASSERT_EQ(gap_disconnect_reason, FLOSS_HCI_ERR_LOCAL_HOST_TERMINATED);
    ASSERT_EQ(gap_disconnect_handle, handle);
    ASSERT_EQ(hid_disconnect_count, 1);
    ASSERT_EQ(hid_disconnect_reason, gap_disconnect_reason);
    ASSERT_NULL(floss_gap_bond_find(&floss_tc_host));
    floss_tc_assert_sim_clean();
}

#if defined(GCU_FLOSS_BOND_TEST)
TEST(undurable_pair_can_connect_but_cannot_claim_saved_host)
{
    start(floss_tc_sim_init(NULL));
    uint16_t handle = floss_tc_host_connect();
    floss_test_store_fail_next_write(FLOSS_STORE_KEY_BOND_BASE);
    floss_tc_host_pair(handle);
    ASSERT_EQ(durable_pair_count, 0);
    ASSERT_EQ(failed_pair_count, 1);
    ASSERT_EQ(pair_failure_status, FLOSS_HCI_ERR_UNSPECIFIED);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(handle, &control, &interrupt);
    ASSERT_EQ(connected_count, 1);
    ASSERT_MEM_EQ(connected_host.b, floss_tc_host.b, sizeof connected_host.b);
    /* The production HAL looks this key up before matching a saved host,
     * setting a profile, or copying a pairing key to HHL settings. */
    ASSERT_NULL(floss_gap_bond_find(&connected_host));
    floss_tc_assert_sim_clean();
}
#endif

static const floss_test_case_t tests[] = {
    TEST_CASE(cancel_first_page_before_calling_second_host),
    TEST_CASE(cancel_absent_host_then_connect_saved_host),
    TEST_CASE(inbound_host_during_outbound_page_reports_actual_peer),
    TEST_CASE(shared_buffer_exhaustion_after_send_preflight),
    TEST_CASE(remote_user_disconnect_reason_reaches_hid_and_gap),
    TEST_CASE(remote_power_off_reason_reaches_hid_and_gap),
    TEST_CASE(link_timeout_reason_reaches_hid_and_gap),
    TEST_CASE(remote_hid_channel_close_eventually_reports_a_link_reason),
    TEST_CASE(host_virtual_cable_unplug_reaches_control_before_local_close),
#if defined(GCU_FLOSS_BOND_TEST)
    TEST_CASE(undurable_pair_can_connect_but_cannot_claim_saved_host),
#endif
};

FLOSS_TEST_MAIN("gcu_host_sweep", tests)
