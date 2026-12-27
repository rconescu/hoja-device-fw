#include "test_common.h"
#include "hci_nonce.h"

static unsigned protected_writes;

static uint8_t protected_write(uint16_t conn, uint16_t handle,
                               const floss_gatt_attr_t *attr, uint16_t offset,
                               const uint8_t *data, uint16_t len, uint8_t flags)
{
    (void)conn;
    (void)handle;
    (void)attr;
    (void)offset;
    (void)data;
    (void)len;
    (void)flags;
    ++protected_writes;
    return 0;
}

static const floss_gatt_attr_t protected_service[] = {
    FLOSS_GATT_PRIMARY_SERVICE16(0xfff0),
    FLOSS_GATT_CHARACTERISTIC(FLOSS_GATT_PROP_WRITE),
    {.type = 0xfff1, .perms = FLOSS_GATT_P_WRITE | FLOSS_GATT_P_WRITE_AUTHEN,
     .write = protected_write, .max_len = 64},
};

TEST(hci_rand_callback_and_cancellation)
{
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_tc_stack_start(transport, NULL);
    gcu_hci_nonce_t state = {0};
    uint8_t out[8] = {0};

    ASSERT_TRUE(gcu_hci_nonce_request(&state));
    gcu_hci_nonce_cancel(&state);
    ASSERT_FALSE(gcu_hci_nonce_request(&state));
    for (unsigned i = 0; i < 200 && state.pending; ++i)
        floss_sim_pump(1);
    ASSERT_FALSE(state.pending);
    ASSERT_FALSE(gcu_hci_nonce_take(&state, out));

    ASSERT_TRUE(gcu_hci_nonce_request(&state));
    for (unsigned i = 0; i < 200 && state.pending; ++i)
        floss_sim_pump(1);
    ASSERT_TRUE(state.ready);
    ASSERT_TRUE(gcu_hci_nonce_take(&state, out));
    ASSERT_FALSE(gcu_hci_nonce_take(&state, out));
    floss_tc_assert_sim_clean();
}

TEST(unauthenticated_att_cannot_reach_handler)
{
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_init_t init = {.transport = transport, .chipset = NULL};
    ASSERT_EQ(floss_init(&init), FLOSS_OK);
    uint16_t base = floss_gatt_register(protected_service,
                                       FLOSS_ARRAY_SIZE(protected_service));
    ASSERT_NE(base, 0);
    ASSERT_EQ(floss_start(), FLOSS_OK);
    floss_sim_pump(100);
    const floss_addr_t peer = {{1, 2, 3, 4, 5, 0xc6}};
    uint16_t link = floss_sim_le_connect(&peer, 1, 1);
    ASSERT_NE(link, FLOSS_SIM_NO_HANDLE);
    floss_sim_pump(20);
    const uint16_t value_handle = (uint16_t)(base + 2);
    const uint8_t request[] = {0x12, (uint8_t)value_handle,
                               (uint8_t)(value_handle >> 8), 0xa5};
    protected_writes = 0;
    ASSERT_EQ(floss_sim_att_send(link, request, sizeof request), FLOSS_OK);
    floss_sim_pump(20);
    uint8_t response[32];
    ASSERT_EQ(floss_sim_att_recv(link, response, sizeof response), 5);
    ASSERT_EQ(response[0], FLOSS_ATT_ERROR_RSP);
    ASSERT_EQ(response[4], FLOSS_ATT_ERR_INSUFFICIENT_AUTHEN);
    ASSERT_EQ(protected_writes, 0);
    floss_tc_assert_sim_clean();
}

#if defined(GCU_SMP_GETTER_TEST)
TEST(smp_policy_snapshot_and_restore)
{
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_tc_stack_start(transport, NULL);
    floss_smp_config_t previous;
    floss_smp_get_config(&previous);
    floss_smp_config_t isolated = previous;
    isolated.io_capability = FLOSS_SMP_IO_KEYBOARD_ONLY;
    isolated.pairable = true;
    isolated.mitm = true;
    isolated.secure_connections = false;
    isolated.secure_connections_only = true;
    isolated.min_key_size = 6;
    ASSERT_EQ(floss_smp_set_config(&isolated), FLOSS_OK);
    floss_smp_config_t effective;
    floss_smp_get_config(&effective);
    ASSERT_EQ(effective.io_capability, FLOSS_SMP_IO_KEYBOARD_ONLY);
    ASSERT_TRUE(effective.mitm);
    ASSERT_TRUE(effective.secure_connections);
    ASSERT_TRUE(effective.secure_connections_only);
    ASSERT_EQ(effective.min_key_size, 7);
    effective.pairable = false;
    floss_smp_get_config(&effective);
    ASSERT_TRUE(effective.pairable);
    ASSERT_EQ(floss_smp_set_config(&previous), FLOSS_OK);
    floss_smp_get_config(&effective);
    ASSERT_MEM_EQ(&effective, &previous, sizeof previous);
}
#endif

static const floss_test_case_t tests[] = {
    TEST_CASE(hci_rand_callback_and_cancellation),
    TEST_CASE(unauthenticated_att_cannot_reach_handler),
#if defined(GCU_SMP_GETTER_TEST)
    TEST_CASE(smp_policy_snapshot_and_restore),
#endif
};
FLOSS_TEST_MAIN("gcu-hci-nonce", tests)
