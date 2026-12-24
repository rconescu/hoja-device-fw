/* Exercise the production FLOSS stack without a radio reset across a sleepy peer. */
#include "test_common.h"
#include "utilities/switch_reconnect_grace.h"

static floss_hid_config_t config;

static bool can_send(void *arg) {
    (void)arg;
    return floss_hid_can_send_now();
}

TEST(paired_host_returns_after_missed_page) {
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_tc_hid_config(&config, 0);  /* HOJA sends each report when the interrupt channel can accept it. */
    config.auto_reconnect = false;   /* The application owns retry policy. */
    floss_tc_stack_start(transport, &config);

    floss_sim_chan_t *control, *interrupt;
    uint16_t original = floss_tc_hid_session(&control, &interrupt);
    ASSERT_EQ(floss_gap_bond_count(), 1);
    ASSERT_TRUE(floss_sim_pump_until(can_send, NULL, 100));
    const uint8_t before[FLOSS_TC_INPUT_LEN] = {0x11, 0, 0, 0, 0, 0};
    ASSERT_EQ(floss_hid_send_input_now(FLOSS_TC_INPUT_ID, before, sizeof before), FLOSS_OK);
    uint8_t frame[64];
    ASSERT_EQ(floss_sim_l2cap_recv_wait(interrupt, frame, sizeof frame), 2 + sizeof before);
    ASSERT_EQ(frame[2], before[0]);

    floss_sim_peer_set_present(&floss_tc_host, false);
    ASSERT_EQ(floss_sim_remote_disconnect(original, FLOSS_HCI_ERR_CONN_TIMEOUT), FLOSS_OK);
    floss_sim_pump(50);
    ASSERT_FALSE(floss_hid_can_send_now());
    ASSERT_EQ(floss_hid_send_input_now(FLOSS_TC_INPUT_ID, before, sizeof before), FLOSS_ERR_STATE);
    uint32_t lost_at = floss_hal_time_us();
    floss_sim_log_clear();

    ASSERT_EQ(floss_hid_connect(&floss_tc_host), FLOSS_OK);
    floss_sim_pump_us(6000000);
    const floss_gap_evt_t *missed = floss_tc_gap_last(FLOSS_GAP_EVT_CONNECT_FAILED);
    ASSERT_NOT_NULL(missed);
    ASSERT_EQ(missed->status, FLOSS_HCI_ERR_PAGE_TIMEOUT);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_CONNECTING);  /* The first page failed, but FLOSS owns its retries. */
    ASSERT_EQ(switch_reconnect_action(floss_hal_time_us(), lost_at, false, true), SWITCH_RECONNECT_WAIT);

    floss_sim_peer_set_present(&floss_tc_host, true);
    floss_sim_log_clear();
    ASSERT_TRUE(floss_tc_wait_hid_connected(5000));
    ASSERT_NOT_NULL(floss_sim_cmd_last(FLOSS_HCI_CREATE_CONNECTION));
    ASSERT_EQ(floss_gap_bond_count(), 1);
    ASSERT_NOT_NULL(floss_sim_cmd_last(FLOSS_HCI_LINK_KEY_REQUEST_REPLY));
    ASSERT_NULL(floss_sim_cmd_last(FLOSS_HCI_IO_CAPABILITY_REQUEST_REPLY));
    ASSERT_NULL(floss_sim_cmd_last(FLOSS_HCI_RESET));

    const floss_sim_link_t *link = floss_sim_link_by_addr(&floss_tc_host);
    ASSERT_NOT_NULL(link);
    ASSERT_TRUE(link->stack_initiated);
    control = floss_sim_chan_find(link->handle, FLOSS_PSM_HID_CONTROL);
    interrupt = floss_sim_chan_find(link->handle, FLOSS_PSM_HID_INTERRUPT);
    ASSERT_NOT_NULL(control);
    ASSERT_NOT_NULL(interrupt);
    ASSERT_EQ(control->state, FLOSS_SIM_CHAN_OPEN);
    ASSERT_EQ(interrupt->state, FLOSS_SIM_CHAN_OPEN);
    ASSERT_LT(control->seq, interrupt->seq);
    ASSERT_EQ(floss_sim_l2cap_pending(interrupt), 0);

    const uint8_t after[FLOSS_TC_INPUT_LEN] = {0x22, 0, 0, 0, 0, 0};
    ASSERT_TRUE(floss_sim_pump_until(can_send, NULL, 100));
    ASSERT_EQ(floss_hid_send_input_now(FLOSS_TC_INPUT_ID, after, sizeof after), FLOSS_OK);
    ASSERT_EQ(floss_sim_l2cap_recv_wait(interrupt, frame, sizeof frame), 2 + sizeof after);
    ASSERT_EQ(frame[0], 0xA1);
    ASSERT_EQ(frame[1], FLOSS_TC_INPUT_ID);
    ASSERT_MEM_EQ(frame + 2, after, sizeof after);
    floss_tc_assert_sim_clean();
}

TEST(abort_in_flight_page_without_restarting) {
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_tc_hid_config(&config, 0);
    config.auto_reconnect = false;
    floss_tc_stack_start(transport, &config);

    floss_sim_chan_t *control, *interrupt;
    uint16_t original = floss_tc_hid_session(&control, &interrupt);
    floss_sim_peer_set_present(&floss_tc_host, false);
    ASSERT_EQ(floss_sim_remote_disconnect(original, FLOSS_HCI_ERR_CONN_TIMEOUT), FLOSS_OK);
    floss_sim_pump(50);
    floss_sim_log_clear();
    ASSERT_EQ(floss_hid_connect(&floss_tc_host), FLOSS_OK);
    floss_sim_pump(20);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_CONNECTING);

    ASSERT_EQ(floss_hid_disconnect(), FLOSS_OK);
    floss_sim_peer_set_present(&floss_tc_host, true);
    floss_sim_pump(50);
    ASSERT_NOT_NULL(floss_sim_cmd_last(FLOSS_HCI_CREATE_CONNECTION_CANCEL));
    floss_sim_log_clear();
    floss_sim_pump_us(6000000);
    ASSERT_NULL(floss_sim_cmd_last(FLOSS_HCI_CREATE_CONNECTION));
    ASSERT_NULL(floss_sim_cmd_last(FLOSS_HCI_RESET));
    ASSERT_FALSE(floss_hid_connected());
    ASSERT_EQ(floss_gap_bond_count(), 1);
    floss_tc_assert_sim_clean();
}

static const floss_test_case_t tests[] = {
    TEST_CASE(paired_host_returns_after_missed_page),
    TEST_CASE(abort_in_flight_page_without_restarting),
};

FLOSS_TEST_MAIN("gcu_hid_resume", tests)
