// Application-level page cancellation regression, linked against the exact
// FLOSS submodule. Keeps GCU-specific tests out of the upstream checkout.
#include "test_common.h"

static floss_hid_config_t config;
static unsigned failures;

static void on_connect_failed(uint8_t reason, uint16_t channel_status)
{
    (void)reason;
    (void)channel_status;
    ++failures;
}

static const floss_hid_callbacks_t callbacks = {
    .on_connect_failed = on_connect_failed,
};

static bool ready(void *unused)
{
    (void)unused;
    return floss_hci_ready();
}

TEST(cancel_first_page_before_calling_second_host)
{
    failures = 0;
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_tc_hid_config(&config, 0);
    config.auto_reconnect = false;
    floss_init_t init = {.transport = transport, .chipset = NULL};
    ASSERT_EQ(floss_init(&init), FLOSS_OK);
    ASSERT_EQ(floss_hid_init(&config, &callbacks), FLOSS_OK);
    ASSERT_EQ(floss_start(), FLOSS_OK);
    ASSERT_TRUE(floss_sim_pump_until(ready, NULL, 5000));
    floss_sim_pump(20);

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

static const floss_test_case_t tests[] = {
    TEST_CASE(cancel_first_page_before_calling_second_host),
};

FLOSS_TEST_MAIN("gcu_host_sweep", tests)
