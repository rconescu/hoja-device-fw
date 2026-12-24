/* Verify the production FLOSS HIDP parser delivers sleep/resume to on_control. */
#include "test_common.h"

static floss_hid_config_t config;

TEST(hidp_suspend_and_resume_delivery)
{
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_tc_hid_config(&config, 1000);
    floss_tc_stack_start(transport, &config);

    uint16_t handle = floss_tc_host_connect();
    floss_tc_host_pair(handle);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(handle, &control, &interrupt);
    ASSERT_NOT_NULL(interrupt);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_CONNECTED);

    /* HIDP transaction type 1 (HID_CONTROL) in the high nibble. */
    const uint8_t suspend[] = { 0x10 | FLOSS_HID_CTRL_SUSPEND };
    ASSERT_EQ(floss_sim_l2cap_send(control, suspend, sizeof suspend), FLOSS_OK);
    floss_sim_pump(20);
    ASSERT_EQ(floss_tc_hid.control_ops, 1);
    ASSERT_EQ(floss_tc_hid.control_op, FLOSS_HID_CTRL_SUSPEND);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_CONNECTED);

    const uint8_t resume[] = { 0x10 | FLOSS_HID_CTRL_EXIT_SUSPEND };
    ASSERT_EQ(floss_sim_l2cap_send(control, resume, sizeof resume), FLOSS_OK);
    floss_sim_pump(20);
    ASSERT_EQ(floss_tc_hid.control_ops, 2);
    ASSERT_EQ(floss_tc_hid.control_op, FLOSS_HID_CTRL_EXIT_SUSPEND);
    ASSERT_EQ(floss_hid_state(), FLOSS_HID_STATE_CONNECTED);

    floss_tc_assert_sim_clean();
}

static const floss_test_case_t tests[] = {
    TEST_CASE(hidp_suspend_and_resume_delivery),
};
FLOSS_TEST_MAIN("gcu_floss_suspend", tests)
