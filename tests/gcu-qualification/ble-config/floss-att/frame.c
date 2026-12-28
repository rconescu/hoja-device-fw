/* Exercise the pinned stack's ATT path with the secure face edit frame size.
 * The production secure callback has separate sanitizer coverage. */
#include "test_common.h"
#include "floss/floss_gatt.h"
#include "floss/floss_le.h"
#include "floss/floss_le_central.h"

#define FACE_FRAME_LEN 54u
#define SECURE_FRAME_MAX 78u

static unsigned writes;
static uint8_t received[FACE_FRAME_LEN];
static unsigned notifications;

static void receive_notification(uint16_t conn, uint16_t handle,
                                 const uint8_t *data, uint16_t len,
                                 bool indication, void *user)
{
    (void)conn;
    (void)handle;
    (void)data;
    (void)len;
    (void)indication;
    (void)user;
    ++notifications;
}

static uint8_t receive_frame(uint16_t conn, uint16_t handle,
                             const floss_gatt_attr_t *attr, uint16_t offset,
                             const uint8_t *data, uint16_t len, uint8_t flags)
{
    (void)conn;
    (void)handle;
    (void)attr;
    if (offset || flags || len != FACE_FRAME_LEN)
        return FLOSS_ATT_ERR_INVALID_VALUE_LEN;
    memcpy(received, data, len);
    ++writes;
    return 0;
}

static const floss_gatt_attr_t service[] = {
    FLOSS_GATT_PRIMARY_SERVICE16(0xFFF0),
    FLOSS_GATT_CHARACTERISTIC(FLOSS_GATT_PROP_WRITE),
    FLOSS_GATT_VALUE16_CB(0xFFF1, FLOSS_GATT_P_WRITE,
                          NULL, receive_frame, SECURE_FRAME_MAX, NULL),
};

static uint16_t setup(uint16_t *value_handle)
{
    floss_transport_t *transport = floss_tc_sim_init(NULL);
    floss_tc_stack_start(transport, NULL);
    uint16_t base = floss_gatt_register(service, 3);
    ASSERT_NE(base, 0);
    *value_handle = (uint16_t)(base + 2);
    writes = 0;
    uint16_t conn = floss_sim_le_connect(&floss_tc_host, 0, 1);
    ASSERT_NE(conn, FLOSS_SIM_NO_HANDLE);
    floss_sim_pump(10);
    return conn;
}

static void exchange(uint16_t conn, uint16_t requested, uint16_t expected)
{
    uint8_t req[3] = {FLOSS_ATT_MTU_REQ, (uint8_t)requested, (uint8_t)(requested >> 8)};
    uint8_t rsp[8];
    ASSERT_EQ(floss_sim_att_send(conn, req, sizeof req), FLOSS_OK);
    floss_sim_pump(10);
    ASSERT_EQ(floss_sim_att_recv(conn, rsp, sizeof rsp), 3);
    ASSERT_EQ(rsp[0], FLOSS_ATT_MTU_RSP);
    ASSERT_EQ(floss_get_le16(rsp + 1), FLOSS_ATT_MTU);
    ASSERT_EQ(floss_le_link(conn)->att_mtu, expected);
}

static void send_face_frame(uint16_t conn, uint16_t handle)
{
    uint8_t req[FACE_FRAME_LEN + 3] = {FLOSS_ATT_WRITE_REQ,
                                       (uint8_t)handle, (uint8_t)(handle >> 8)};
    for (unsigned i = 0; i < FACE_FRAME_LEN; ++i)
        req[i + 3] = (uint8_t)(i ^ 0xA5u);
    uint8_t rsp[8];
    ASSERT_EQ(floss_sim_att_send(conn, req, sizeof req), FLOSS_OK);
    floss_sim_pump(10);
    ASSERT_EQ(floss_sim_att_recv(conn, rsp, sizeof rsp), 1);
    ASSERT_EQ(rsp[0], FLOSS_ATT_WRITE_RSP);
    ASSERT_EQ(writes, 1);
    ASSERT_MEM_EQ(received, req + 3, FACE_FRAME_LEN);
    floss_tc_assert_sim_clean();
}

TEST(face_frame_at_minimum_mtu)
{
    uint16_t handle;
    uint16_t conn = setup(&handle);
    exchange(conn, FACE_FRAME_LEN + 3, FACE_FRAME_LEN + 3);
    send_face_frame(conn, handle);
}

TEST(face_frame_at_stack_max_mtu)
{
    uint16_t handle;
    uint16_t conn = setup(&handle);
    exchange(conn, 247, FLOSS_ATT_MTU);
    send_face_frame(conn, handle);
}

TEST(face_frame_over_negotiated_mtu_rejected)
{
    uint16_t handle;
    uint16_t conn = setup(&handle);
    exchange(conn, FACE_FRAME_LEN + 2, FACE_FRAME_LEN + 2);
    uint8_t req[FACE_FRAME_LEN + 3] = {FLOSS_ATT_WRITE_REQ,
                                       (uint8_t)handle, (uint8_t)(handle >> 8)};
    uint8_t rsp[8];
    ASSERT_EQ(floss_sim_att_send(conn, req, sizeof req), FLOSS_OK);
    floss_sim_pump(10);
    ASSERT_EQ(floss_sim_att_recv(conn, rsp, sizeof rsp), 5);
    ASSERT_EQ(rsp[0], FLOSS_ATT_ERROR_RSP);
    ASSERT_EQ(rsp[4], FLOSS_ATT_ERR_INVALID_PDU);
    ASSERT_EQ(writes, 0);
    floss_tc_assert_sim_clean();
}

TEST(oversized_client_notification_dropped)
{
    uint16_t handle;
    uint16_t conn = setup(&handle);
    (void)handle;
    notifications = 0;
    floss_gattc_set_notify_handler(receive_notification, NULL);
    uint8_t notification[24] = {FLOSS_ATT_NOTIFY, 1, 0};
    ASSERT_EQ(floss_sim_att_send(conn, notification, 23), FLOSS_OK);
    floss_sim_pump(10);
    ASSERT_EQ(notifications, 1);
    ASSERT_EQ(floss_sim_att_send(conn, notification, sizeof notification), FLOSS_OK);
    floss_sim_pump(10);
    ASSERT_EQ(notifications, 1);
    floss_tc_assert_sim_clean();
}

static const floss_test_case_t tests[] = {
    TEST_CASE(face_frame_at_minimum_mtu),
    TEST_CASE(face_frame_at_stack_max_mtu),
    TEST_CASE(face_frame_over_negotiated_mtu_rejected),
    TEST_CASE(oversized_client_notification_dropped),
};
FLOSS_TEST_MAIN("gcu_floss_att_frame", tests)
