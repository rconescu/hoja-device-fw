#include <assert.h>
#include <string.h>

#include "floss/floss.h"
// The production opt-in build applies the pinned SMP snapshot patch first.
void floss_smp_get_config(floss_smp_config_t *out);

// Compile the actual production callback bodies, not a rewritten protocol.
#include "../../../library/HOJA-LIB-RP2040/src/hal/rp2040/ble_config.c"

static uint8_t security_level;
static uint64_t now_us = 100;
static floss_smp_config_t policy;
static unsigned policy_sets;
static unsigned advertisements;
static unsigned advertising_stops;
static unsigned disconnections;
static unsigned passkey_replies;
static unsigned input_notifies;
static uint16_t last_input_conn;
static bool input_can_send;
static bool input_handoff_during_fresh;
static uint16_t last_disconnected;
static floss_err_t disconnect_result = FLOSS_OK;
static uint16_t tracked_extra = 0xFFFFu;
static battery_status_s test_battery;
static fuelgauge_status_s test_gauge;
static uint8_t test_config[2048];
static uint32_t test_config_size = 65;
static const uint16_t test_block_sizes[CFG_BLOCK_MAX] = {
    GAMEPAD_CFB_SIZE, HOVER_CFB_SIZE, ANALOG_CFB_SIZE, RGB_CFB_SIZE,
    TRIGGER_CFB_SIZE, IMU_CFB_SIZE, HAPTIC_CFB_SIZE, USER_CFB_SIZE,
    INPUT_CFB_SIZE
};
static userConfig_s test_user;
userConfig_s *user_config = &test_user;
void battery_get_status(battery_status_s *out) { *out = test_battery; }
void fuelgauge_get_status(fuelgauge_status_s *out) { *out = test_gauge; }
uint16_t transport_bt_static_external_version(void) { return 0xB005u; }
bool settings_config_block_bytes(cfg_block_t block, uint8_t **data, uint32_t *size)
{
    if (block >= CFG_BLOCK_MAX)
        return false;
    *data = test_config;
    *size = block == CFG_BLOCK_GAMEPAD ? test_config_size : test_block_sizes[block];
    return true;
}

const hoja_config_s *hoja_config_get(void) { return NULL; }
void floss_smp_get_config(floss_smp_config_t *out) { *out = policy; }
floss_err_t floss_smp_set_config(const floss_smp_config_t *cfg)
{
    policy = *cfg;
    ++policy_sets;
    return FLOSS_OK;
}
boot_update_status_t boot_update_begin(const boot_update_part_s *parts, uint8_t count)
{
    (void)parts; (void)count;
    return BOOT_UPDATE_UNSUPPORTED;
}
boot_update_status_t boot_update_data(uint32_t offset, const uint8_t *data, uint32_t len)
{
    (void)offset; (void)data; (void)len;
    return BOOT_UPDATE_UNSUPPORTED;
}
uint32_t boot_update_written(void) { return 0; }
bool boot_update_active(void) { return false; }
void mapper_hold_neutral(bool hold) { (void)hold; }
void hover_access_safe(mapper_input_s *out) { memset(out, 0, sizeof *out); }
floss_err_t floss_hci_cmd(uint16_t opcode, const void *params, uint8_t len,
                          floss_hci_cmd_cb cb, void *ctx)
{
    (void)opcode; (void)params; (void)len; (void)cb; (void)ctx;
    return FLOSS_OK;
}
floss_err_t floss_gatt_notify(uint16_t conn, uint16_t handle,
                              const uint8_t *data, uint16_t len)
{
    (void)handle;
    if (len && data[0] == BLE_CFG_TO_APP_INPUT)
    {
        ++input_notifies;
        last_input_conn = conn;
    }
    return FLOSS_OK;
}
int floss_hal_store_read(uint16_t key, void *buf, uint16_t len)
{
    (void)key; (void)buf; (void)len;
    return FLOSS_ERR_NOT_FOUND;
}
bool floss_hci_acl_can_send_fresh(uint16_t handle, uint8_t max_inflight)
{
    (void)handle; (void)max_inflight;
    if (input_handoff_during_fresh)
    {
        input_handoff_during_fresh = false;
        _ble_cfg_conn = 2u;
        webusb_set_sink(&_ble_cfg_sink);
    }
    return input_can_send;
}
const floss_le_link_t *floss_le_link(uint16_t handle)
{
    (void)handle;
    return NULL;
}
int floss_le_link_index(uint16_t handle) { return handle == tracked_extra ? 1 : -1; }
void mapper_app_heard(void) {}
static const webusb_sink_s *test_sink;
static const webusb_sink_s interloper_sink = {0};
static uint32_t test_sink_generation = 2u;
static bool interloper_on_claim;
static unsigned dispatched_config_packets;
static unsigned secure_config_packets;
static bool suppress_secure_reply;
static unsigned stream_stops;
const webusb_sink_s *webusb_get_sink(void) { return test_sink; }
void webusb_set_sink(const webusb_sink_s *sink)
{
    test_sink = sink;
    test_sink_generation += 2u;
}
webusb_session_s webusb_session_capture(void)
{
    return (webusb_session_s){test_sink, test_sink_generation};
}
bool webusb_session_current(webusb_session_s session)
{
    return session.sink == test_sink && session.generation == test_sink_generation;
}
bool webusb_command_handler_session(webusb_session_s session,
                                    uint8_t *data, uint32_t size)
{
    if (!webusb_session_current(session))
        return false;
    if (size == 2u && data[0] == 1u && data[1] == 2u)
        ++dispatched_config_packets;
    else
    {
        ++secure_config_packets;
        if (!suppress_secure_reply)
        {
            uint8_t reply[64] = {0};
            uint16_t reply_size;
            if (size == 8u && data[0] == 0xB3u && data[1] == 1u && data[2] == 1u)
            {
                memcpy(reply, (const uint8_t[]){0xB3u, 1u, 1u, 0u, data[3]}, 5);
                reply_size = 5u;
            }
            else if (size == 40u && data[0] == 0xB5u && data[1] == 1u &&
                     data[2] == 1u && data[3] < 4u)
            {
                memcpy(reply, (const uint8_t[]){0xB5u, 1u, 1u, 0u, data[3]}, 5);
                reply_size = 5u;
            }
            else if (size == 4u && data[0] == 0xB4u && data[1] == 1u &&
                     data[2] == 6u && data[3] >= 5u && data[3] <= 50u)
            {
                memcpy(reply, (const uint8_t[]){0xB4u, 1u, 6u, 0u, data[3]}, 5);
                reply_size = 5u;
            }
            else if (size == 3u && data[0] == WEBUSB_ID_PROFILE &&
                     data[1] == 0u && data[2] == 0u)
            {
                memcpy(reply, (const uint8_t[]){WEBUSB_ID_PROFILE, 0u, 1u, 4u, 2u, 0u}, 6);
                memcpy(reply + 6, "Arcade", 6);
                reply_size = 30u;
            }
            else if (size == 4u && data[0] == 0xB6u && data[1] == 1u && data[2] < 4u)
            {
                memcpy(reply, (const uint8_t[]){0xB6u, 1u, data[2], data[3], 0u,
                                                65u, 0u, 0u, 0u, 0u, 0u}, 11);
                reply_size = 11u;
            }
            else if (size >= 8u && data[0] == 0xB7u && data[1] == 1u && data[2] <= 3u)
            {
                assert((data[2] == 0u && size == 18u) ||
                       (data[2] == 1u && size >= 11u && size <= 42u) ||
                       (data[2] >= 2u && size == 8u));
                memcpy(reply, (const uint8_t[]){0xB7u, 1u, data[2], 0u,
                                                data[3], data[2] == 1u ? (uint8_t)(data[8] + 1u) : 0u}, 6);
                memcpy(reply + 6, data + 4, 4);
                reply_size = 10u;
            }
            else if (size == 3u && data[0] == 0xB1u && data[1] == 1u && data[2] == 0xffu)
            {
                reply[0] = 0xB1u;
                reply[1] = 1u;
                reply[4] = 0xffu;
                reply[5] = 0xffu;
                reply_size = 17u;
            }
            else if (size == 10u && data[0] == 0xB2u && data[1] == 1u &&
                     data[2] == 1u && data[3] == 0u)
            {
                memcpy(reply, (const uint8_t[]){0xB2u, 1u, 1u, 0u, 0u}, 5u);
                reply_size = 5u;
            }
            else
            {
                assert(size == 3u && data[0] == 0xB4u && data[1] == 1u);
                reply[0] = 0xB4u;
                reply[1] = 1u;
                reply[2] = data[2];
                reply_size = data[2] == 3u ? sizeof reply : 3u;
            }
            assert(_secure_sink_send_session(session, reply, reply_size));
        }
    }
    return true;
}
void webusb_send_rawinput(uint64_t timestamp) { (void)timestamp; }
void webusb_drain_replies(void) {}
void webusb_stream_stop(void) { ++stream_stops; }
bool webusb_set_sink_if_current(const webusb_sink_s *expected,
                                const webusb_sink_s *replacement)
{
    if (test_sink != expected)
        return false;
    webusb_set_sink(replacement);
    return true;
}
bool webusb_set_sink_if_session(webusb_session_s expected,
                                const webusb_sink_s *replacement)
{
    if (interloper_on_claim) {
        interloper_on_claim = false;
        webusb_set_sink(&interloper_sink);
    }
    if (!webusb_session_current(expected))
        return false;
    webusb_set_sink(replacement);
    return true;
}
void floss_le_adv_params_defaults(floss_le_adv_params_t *p) { memset(p, 0, sizeof *p); }
floss_err_t floss_le_adv_set_params(const floss_le_adv_params_t *p)
{
    (void)p;
    return FLOSS_OK;
}
void floss_le_ad_init(floss_le_ad_t *ad) { memset(ad, 0, sizeof *ad); }
bool floss_le_ad_flags(floss_le_ad_t *ad, uint8_t flags)
{
    (void)ad; (void)flags;
    return true;
}
bool floss_le_ad_add(floss_le_ad_t *ad, uint8_t type, const uint8_t *data, uint8_t len)
{
    (void)ad; (void)type; (void)data; (void)len;
    return true;
}
bool floss_le_ad_name(floss_le_ad_t *ad, const char *name)
{
    (void)ad; (void)name;
    return true;
}
floss_err_t floss_le_adv_set_data(const uint8_t *data, uint8_t len)
{
    (void)data; (void)len;
    return FLOSS_OK;
}
floss_err_t floss_le_adv_set_scan_rsp(const uint8_t *data, uint8_t len)
{
    (void)data; (void)len;
    return FLOSS_OK;
}
floss_err_t floss_le_adv_start(void) { ++advertisements; return FLOSS_OK; }
floss_err_t floss_le_adv_stop(void) { ++advertising_stops; return FLOSS_OK; }
floss_err_t floss_le_disconnect(uint16_t handle, uint8_t reason)
{
    (void)reason;
    last_disconnected = handle;
    ++disconnections;
    return disconnect_result;
}
floss_err_t floss_smp_passkey_reply(uint16_t handle, uint32_t passkey)
{
    (void)handle; (void)passkey;
    ++passkey_replies;
    return FLOSS_OK;
}

uint8_t floss_smp_security_level(uint16_t handle)
{
    assert(handle == 1);
    return security_level;
}

uint64_t sys_hal_now_us(void) { return now_us; }

static void make_ack(uint8_t ack[18], uint32_t response_sequence)
{
    memset(ack, 0, 18);
    ack[0] = 1;
    ack[1] = GCU_SECURE_OP_ACK;
    for (unsigned i = 0; i < 8; ++i)
        ack[2 + i] = (uint8_t)(_secure_channel.nonce >> (8u * i));
    uint32_t sequence = _secure_channel.next_sequence;
    for (unsigned i = 0; i < 4; ++i)
    {
        ack[10 + i] = (uint8_t)(sequence >> (8u * i));
        ack[14 + i] = (uint8_t)(response_sequence >> (8u * i));
    }
}

static void ack_reply(uint32_t response_sequence)
{
    uint8_t ack[18];
    make_ack(ack, response_sequence);
    assert(_secure_reply_pending && _secure_reply_sequence == response_sequence);
    assert(_secure_rx_write(1, 0, NULL, 0, ack, sizeof ack, 0) == 0);
    assert(!_secure_reply_pending);
}

static void read_config_chunk(uint8_t block, uint8_t part, uint8_t status,
                              uint8_t expected_count)
{
    uint8_t request[16] = {1, GCU_SECURE_OP_CONFIG_CHUNK};
    uint32_t sequence = _secure_channel.next_sequence;
    for (unsigned i = 0; i < 8; ++i)
        request[2 + i] = (uint8_t)(_secure_channel.nonce >> (8u * i));
    for (unsigned i = 0; i < 4; ++i)
        request[10 + i] = (uint8_t)(sequence >> (8u * i));
    request[14] = block;
    request[15] = part;
    assert(_secure_rx_write(1, 0, NULL, 0, request, sizeof request, 0) == 0);
    uint8_t reply[BLE_SECURE_CONFIG_REPLY_HEADER + BLE_SECURE_CONFIG_CHUNK_LEN];
    assert(_secure_reply_read(1, 0, NULL, 0, reply, 20) == 20);
    assert(_secure_reply_read(1, 0, NULL, 20, reply + 20, sizeof reply - 20) ==
           BLE_SECURE_CONFIG_REPLY_HEADER + expected_count - 20);
    assert(memcmp(reply, request, GCU_SECURE_FRAME_HEADER) == 0);
    assert(reply[14] == block && reply[15] == part && reply[16] == status);
    assert(reply[23] == expected_count);
    if (block < CFG_BLOCK_MAX)
    {
        uint32_t size = block == CFG_BLOCK_GAMEPAD ? test_config_size : test_block_sizes[block];
        assert(((uint32_t)reply[17] | (uint32_t)reply[18] << 8) == size);
        uint32_t crc = crc32_compute(test_config, size);
        for (unsigned i = 0; i < 4; ++i)
            assert(reply[19 + i] == (uint8_t)(crc >> (8u * i)));
        for (unsigned i = 0; i < expected_count; ++i)
            assert(reply[24 + i] == test_config[(uint32_t)part * 32u + i]);
    }
    ack_reply(sequence);
}

int main(void)
{
    static const webusb_sink_s dongle_sink = {0};
    static const webusb_sink_s replacement_sink = {0};
    test_sink = &dongle_sink;
    _ble_cfg_allow(true);
    assert(test_sink == &_ble_cfg_sink && _ble_cfg_prev_sink == &dongle_sink);
    _ble_cfg_allow(false);
    assert(test_sink == &dongle_sink); // A live predecessor is restored.
    _ble_cfg_allow(true);
    ble_config_dongle_stopped();
    _ble_cfg_allow(false);
    assert(test_sink == NULL); // A stopped dongle is not resurrected.
    _ble_cfg_allow(true);
    test_sink = &replacement_sink;
    _ble_cfg_allow(false);
    assert(test_sink == &replacement_sink); // A newer owner keeps its sink.
    _ble_cfg_allow(true);
    webusb_session_s stale_ble = _ble_cfg_session;
    webusb_set_sink(&_ble_cfg_sink); // Same pointer, but a new transport claim.
    assert(!webusb_session_current(stale_ble));
    const uint8_t stale_reply[] = {1u, 2u};
    assert(!_ble_cfg_sink_send_session(stale_ble, stale_reply, sizeof stale_reply));
    _ble_cfg_allow(false);
    assert(test_sink == &_ble_cfg_sink); // The stale close cannot release it.
    webusb_set_sink(NULL);
    test_sink = NULL;
    _ble_cfg_conn = 1u;
    _ble_cfg_allow(true);
    const uint8_t legacy_packet[] = {BLE_CFG_TO_PAD_DATA, 1u, 2u};
    assert(_ble_cfg_rx_write(1u, 0, NULL, 0, legacy_packet,
                             sizeof legacy_packet, 0) == 0);
    _ble_cfg_allow(false);
    _ble_cfg_allow(true); // Same sink pointer, different BLE link.
    _ble_cfg_dispatch_queued();
    assert(dispatched_config_packets == 0u);
    assert(_ble_cfg_rx_write(1u, 0, NULL, 0, legacy_packet,
                             sizeof legacy_packet, 0) == 0);
    _ble_cfg_dispatch_queued();
    assert(dispatched_config_packets == 1u);
    _ble_cfg_allow(false);
    _ble_cfg_conn = 0xFFFFu;
    assert(_secure_service[2].perms == FLOSS_GATT_P_READ);
    assert(_secure_service[4].perms == FLOSS_GATT_P_WRITE);
    assert(_secure_service[6].perms == FLOSS_GATT_P_READ);
    assert(_secure_webusb_allowed((const uint8_t[]){0xB3u, 1u, 0u}, 3u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xBAu, 1u, 0u}, 3u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xBAu, 1u, 1u, 0u, 0u, 0x0fu, 0xe4u}, 7u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xBAu, 1u, 1u, 0u, 0u, 0x10u, 0u}, 7u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xBAu, 1u, 1u, 0u}, 4u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB4u, 1u, 0u}, 3u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB5u, 1u, 0u}, 3u));
    assert(_secure_webusb_allowed((const uint8_t[]){WEBUSB_ID_PROFILE, 0u, 0u}, 3u));
    assert(!_secure_webusb_allowed((const uint8_t[]){WEBUSB_ID_PROFILE, 1u, 0u}, 3u));
    assert(!_secure_webusb_allowed((const uint8_t[]){WEBUSB_ID_PROFILE, 0u, 1u}, 3u));
    assert(!_secure_webusb_allowed((const uint8_t[]){WEBUSB_ID_PROFILE, 0u, 0u, 0u}, 4u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB6u, 1u, 2u, 0xffu}, 4u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB6u, 1u, 4u, 0xffu}, 4u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB6u, 2u, 2u, 0xffu}, 4u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB7u, 1u, 0u, 2u, 1u, 0u, 0u, 0u,
                                                   65u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u}, 18u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB7u, 1u, 1u, 2u, 1u, 0u, 0u, 0u,
                                                   0u, 1u, 0xA5u}, 11u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB7u, 1u, 2u, 2u, 1u, 0u, 0u, 0u}, 8u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB7u, 1u, 3u, 2u, 1u, 0u, 0u, 0u}, 8u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB7u, 1u, 0u, 2u, 0u, 0u, 0u, 0u,
                                                    65u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u}, 18u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB7u, 1u, 1u, 2u, 1u, 0u, 0u, 0u,
                                                    0u, 2u, 0xA5u}, 11u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB1u, 1u, 0xffu}, 3u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB1u, 2u, 0xffu}, 3u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB1u, 1u, 0xffu, 0u}, 4u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 1u, 0xffu}, 4u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 1u, 0u, 1u, 2u, 3u, 4u, 5u, 6u}, 10u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 2u, 0u, 2u, 2u, 1u, 2u, 3u, 4u, 5u, 6u}, 12u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 3u, 0u, 2u, 1u, 2u, 3u, 4u, 5u, 6u}, 11u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 4u, 0u, 1u, 2u, 3u, 4u, 5u, 6u}, 10u));
    assert(_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 5u, 0u, 3u, 1u, 2u, 3u, 4u, 5u, 6u}, 11u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 0u}, 3u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 2u, 0u, 2u, 2u}, 6u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 3u, 0u, 2u}, 5u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 1u, 0xffu, 1u, 2u, 3u, 4u, 5u, 6u}, 10u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB2u, 1u, 5u, 0u, 4u, 1u, 2u, 3u, 4u, 5u, 6u}, 11u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB7u, 1u, 0u}, 3u));
    assert(!_secure_webusb_allowed((const uint8_t[]){0xB4u, 1u}, 2u));
    uint8_t readback[8] = {0};
    assert(_secure_nonce_read(1, 0, NULL, 0, readback, sizeof readback) ==
           -FLOSS_ATT_ERR_READ_NOT_PERMITTED);
    uint8_t ping_reply[GCU_SECURE_FRAME_HEADER] = {0};
    assert(_secure_reply_read(1, 0, NULL, 0, ping_reply, sizeof ping_reply) ==
           -FLOSS_ATT_ERR_READ_NOT_PERMITTED);
    uint8_t preactivation_ping[14] = {1, GCU_SECURE_OP_PING};
    assert(_secure_rx_write(1, 0, NULL, 0, preactivation_ping,
                            sizeof preactivation_ping, 0) == FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    _secure_mode = true;
    _secure_conn = 1;
    _secure_active_smp = policy;
    _secure_smp_saved = true;
    _secure_link_epoch = 3;
    _secure_nonce.ready = true;
    uint8_t nonce[8] = {1, 2, 3, 4, 5, 6, 7, 8};
    memcpy(_secure_nonce.value, nonce, sizeof nonce);
    security_level = 3;
    assert(_secure_nonce_read(1, 0, NULL, 0, readback, sizeof readback) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_AUTHEN);
    assert(_secure_nonce.ready && !_secure_channel.session.active);
    security_level = 4;
    assert(_secure_nonce_read(1, 0, NULL, 0, readback, sizeof readback) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_AUTHEN);
    assert(_secure_nonce.ready && !_secure_channel.session.active);
    floss_smp_evt_t bonded = {.type = FLOSS_SMP_EVT_PAIRING_COMPLETE,
                              .handle = 1, .bonded = true, .level = 4};
    _secure_smp_event(&bonded, NULL);
    assert(_secure_bond_confirmed);
    interloper_on_claim = true;
    assert(_secure_nonce_read(1, 0, NULL, 0, readback, sizeof readback) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    assert(test_sink == &interloper_sink && !_secure_channel.session.active);
    webusb_set_sink(NULL);
    nonce[0]++;
    _secure_nonce.ready = true;
    memcpy(_secure_nonce.value, nonce, sizeof nonce);
    assert(_secure_nonce_read(1, 0, NULL, 0, readback, sizeof readback) == 8);
    assert(memcmp(readback, nonce, sizeof nonce) == 0);
    assert(_secure_channel.session.active && !_secure_nonce.ready);
    assert(_secure_nonce_read(1, 0, NULL, 4, readback, 4) == 4);
    assert(memcmp(readback, nonce + 4, 4) == 0);

    uint8_t ping[14] = {1, GCU_SECURE_OP_PING};
    memcpy(ping + 2, nonce, sizeof nonce);
    ping[10] = 1;
    assert(_secure_reply_read(1, 0, NULL, 0, ping_reply, sizeof ping_reply) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    assert(_secure_rx_write(1, 0, NULL, 0, ping, sizeof ping, 0) == 0);
    assert(_secure_rx_write(1, 0, NULL, 0, ping, sizeof ping, 0) ==
           FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    assert(_secure_reply_read(1, 0, NULL, 15, ping_reply, sizeof ping_reply) ==
           -FLOSS_ATT_ERR_INVALID_OFFSET);
    assert(_secure_reply_read(1, 0, NULL, 0, ping_reply, 5) == 5);
    assert(_secure_reply_read(1, 0, NULL, 5, ping_reply + 5, 9) == 9);
    assert(memcmp(ping_reply, ping, sizeof ping_reply) == 0);
    assert(_secure_reply_read(1, 0, NULL, 14, ping_reply, sizeof ping_reply) == 0);
    assert(_secure_reply_pending);
    uint8_t bad_ack[18];
    make_ack(bad_ack, 2);
    assert(_secure_rx_write(1, 0, NULL, 0, bad_ack, sizeof bad_ack, 0) ==
           FLOSS_ATT_ERR_INVALID_VALUE_LEN);
    assert(_secure_channel.next_sequence == 2);
    ack_reply(1);
    assert(_secure_channel.next_sequence == 3);
    uint8_t status[14] = {1, GCU_SECURE_OP_STATUS};
    memcpy(status + 2, nonce, sizeof nonce);
    status[10] = 3;
    test_battery = (battery_status_s){.connected = true, .plugged = true,
                                      .charging = true};
    test_gauge = (fuelgauge_status_s){.connected = true, .percent = 61,
                                     .display_available = true, .display_percent = 64};
    assert(_secure_rx_write(1, 0, NULL, 0, status, sizeof status, 0) == 0);
    uint8_t status_reply[BLE_SECURE_STATUS_LEN] = {0};
    assert(_secure_reply_read(1, 0, NULL, 0, status_reply, 10) == 10);
    assert(_secure_reply_read(1, 0, NULL, 10, status_reply + 10, 7) == 7);
    assert(memcmp(status_reply, status, sizeof status) == 0);
    assert(status_reply[14] == 23 && status_reply[15] == 64 && status_reply[16] == 61);
    ack_reply(3);
    status[10] = 5;
    test_battery = (battery_status_s){0};
    test_gauge = (fuelgauge_status_s){0};
    assert(_secure_rx_write(1, 0, NULL, 0, status, sizeof status, 0) == 0);
    assert(_secure_reply_read(1, 0, NULL, 0, status_reply, sizeof status_reply) ==
           BLE_SECURE_STATUS_LEN);
    assert(status_reply[14] == 0 && status_reply[15] == 0xFF && status_reply[16] == 0xFF);
    ack_reply(5);
    assert(_secure_channel.next_sequence == 7);
    for (unsigned i = 0; i < sizeof test_config; ++i)
        test_config[i] = (uint8_t)(i ^ 0x5au);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 0, 0, 32);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 1, 0, 32);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 2, 0, 1);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 3, 0, 0);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 4, 2, 0);
    test_config_size = sizeof test_config;
    read_config_chunk(CFG_BLOCK_GAMEPAD, 63, 0, 32);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 64, 0, 0);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 65, 2, 0);
    read_config_chunk(CFG_BLOCK_GAMEPAD, 255, 2, 0);
    read_config_chunk(CFG_BLOCK_MAX, 0, 1, 0);
    assert(_secure_channel.next_sequence == 27);
    assert(_secure_rx_write(1, 0, NULL, 0, ping, sizeof ping, 0) ==
           FLOSS_ATT_ERR_UNLIKELY);
    _secure_bond_confirmed = false;
    assert(_secure_rx_write(1, 0, NULL, 0, ping, sizeof ping, 0) ==
           FLOSS_ATT_ERR_INSUFFICIENT_AUTHEN);
    _secure_bond_confirmed = true;
    ping[1] = GCU_SECURE_OP_WEBUSB;
    ping[10] = 27;
    uint8_t sensitive[15];
    memcpy(sensitive, ping, sizeof ping);
    sensitive[14] = WEBUSB_ID_WRITE_CONFIG_BLOCK;
    assert(_secure_rx_write(1, 0, NULL, 0, sensitive, sizeof sensitive, 0) ==
           FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    assert(_secure_channel.next_sequence == 27);
    uint8_t secure_web[17] = {1, GCU_SECURE_OP_WEBUSB};
    memcpy(secure_web + 2, nonce, sizeof nonce);
    secure_web[10] = 27;
    secure_web[14] = 0xB4u;
    secure_web[15] = 1u;
    secure_web[16] = 2u;
    assert(_secure_rx_write(1, 0, NULL, 0, secure_web,
                            sizeof secure_web, 0) == 0);
    uint8_t web_reply[BLE_SECURE_REPLY_MAX] = {0};
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    mapper_input_s quiet = {0};
    _secure_task(now_us, &quiet);
    assert(secure_config_packets == 1u);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 19);
    assert(memcmp(web_reply, secure_web, GCU_SECURE_FRAME_HEADER) == 0);
    assert(web_reply[14] == 0u && web_reply[15] == 3u &&
           web_reply[16] == 0xB4u && web_reply[17] == 1u && web_reply[18] == 2u);
    ack_reply(27);
    secure_web[10] = 29;
    secure_web[16] = 3u;
    assert(_secure_rx_write(1, 0, NULL, 0, secure_web,
                            sizeof secure_web, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, 20) == 20);
    assert(_secure_reply_read(1, 0, NULL, 20, web_reply + 20, 60) == 60);
    assert(web_reply[14] == 0u && web_reply[15] == 64u &&
           web_reply[16] == 0xB4u && web_reply[18] == 3u);
    ack_reply(29);
    secure_web[10] = 31;
    secure_web[14] = 0xB1u;
    secure_web[15] = 1u;
    secure_web[16] = 0xffu;
    assert(_secure_rx_write(1, 0, NULL, 0, secure_web,
                            sizeof secure_web, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 33);
    assert(web_reply[14] == 0u && web_reply[15] == 17u &&
           web_reply[16] == 0xB1u && web_reply[17] == 1u &&
           web_reply[20] == 0xffu && web_reply[21] == 0xffu);
    ack_reply(31);
    uint8_t unguarded_host_edit[20] = {1, GCU_SECURE_OP_WEBUSB};
    memcpy(unguarded_host_edit + 2, nonce, sizeof nonce);
    unguarded_host_edit[10] = 33;
    memcpy(unguarded_host_edit + 14, (const uint8_t[]){0xB2u, 1u, 2u, 0u, 2u, 2u}, 6u);
    assert(_secure_rx_write(1, 0, NULL, 0, unguarded_host_edit,
                            sizeof unguarded_host_edit, 0) == FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    assert(_secure_channel.next_sequence == 33);
    uint8_t guarded_host_edit[24] = {1, GCU_SECURE_OP_WEBUSB};
    memcpy(guarded_host_edit + 2, nonce, sizeof nonce);
    guarded_host_edit[10] = 33;
    memcpy(guarded_host_edit + 14,
           (const uint8_t[]){0xB2u, 1u, 1u, 0u, 1u, 2u, 3u, 4u, 5u, 6u}, 10u);
    assert(_secure_rx_write(1, 0, NULL, 0, guarded_host_edit,
                            sizeof guarded_host_edit, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 21);
    assert(web_reply[14] == 0u && web_reply[15] == 5u &&
           memcmp(web_reply + 16, (const uint8_t[]){0xB2u, 1u, 1u, 0u, 0u}, 5u) == 0);
    ack_reply(33);
    suppress_secure_reply = true;
    secure_web[10] = 35;
    assert(_secure_rx_write(1, 0, NULL, 0, secure_web,
                            sizeof secure_web, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(secure_config_packets == 5u);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    _secure_task(now_us + BLE_SECURE_COMMAND_TIMEOUT_US, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 16);
    assert(web_reply[14] == 2u && web_reply[15] == 0u);
    ack_reply(35);
    secure_web[10] = 37;
    assert(!_secure_sink_send_session(_secure_webusb_session,
                                     (const uint8_t[]){0xB4u, 1u, 2u}, 3u));
    assert(_secure_rx_write(1, 0, NULL, 0, secure_web,
                            sizeof secure_web, 0) == FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    assert(_secure_channel.next_sequence == 37);
    ping[1] = GCU_SECURE_OP_PING;
    ping[10] = 37;
    assert(_secure_rx_write(1, 0, NULL, 0, ping, sizeof ping,
                            FLOSS_GATT_WRITE_F_CMD) == FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    security_level = 3;
    assert(_secure_rx_write(1, 0, NULL, 0, ping, sizeof ping, 0) ==
           FLOSS_ATT_ERR_INSUFFICIENT_AUTHEN);
    assert(!_secure_channel.session.active);

    _secure_mode = false;
    _secure_conn = 0xFFFFu;
    _secure_base_handle = 10;
    _ble_cfg_conn = 0xFFFFu;
    _ble_cfg_beacon_until = 0;
    _ble_cfg_beacon_pending = false;
    policy.pairable = false;
    policy.min_key_size = 12;
    floss_smp_config_t previous = policy;
    mapper_input_s input = {0};
    input.presses[INPUT_CODE_HOME] = 1;
    input.presses[INPUT_CODE_START] = 1;
    input.presses[INPUT_CODE_SELECT] = 1;
    assert(!_ble_cfg_legacy_chord(&input));
    _secure_task(100, &input);
    assert(!_secure_mode);
    _secure_task(100 + BLE_SECURE_HOLD_US, &input);
    assert(_secure_mode && advertisements == 1 && policy_sets == 1);
    assert(policy.pairable && policy.mitm && policy.secure_connections_only &&
           policy.min_key_size == 16 &&
           policy.io_capability == FLOSS_SMP_IO_KEYBOARD_ONLY);
    assert(_ble_cfg_rx_write(1, 0, NULL, 0, ping, sizeof ping, 0) ==
           FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    memset(&input, 0, sizeof input);
    input.presses[INPUT_CODE_START] = 1;
    input.presses[INPUT_CODE_SELECT] = 1;
    assert(_ble_cfg_legacy_chord(&input));
    memset(&input, 0, sizeof input);
    _secure_task(100 + BLE_SECURE_HOLD_US + BLE_SECURE_BEACON_US, &input);
    assert(!_secure_mode && advertising_stops == 1 &&
           memcmp(&policy, &previous, sizeof policy) == 0);

    input.presses[INPUT_CODE_HOME] = 1;
    input.presses[INPUT_CODE_START] = 1;
    input.presses[INPUT_CODE_SELECT] = 1;
    _secure_task(100000000, &input);
    _secure_task(100000000 + BLE_SECURE_HOLD_US, &input);
    assert(_secure_mode);
    _secure_conn = 1;
    _ble_cfg_conn = 1;
    _ble_cfg_game = true;
    _secure_task(100000000 + BLE_SECURE_HOLD_US + 1, &input);
    assert(!_secure_mode && disconnections == 1 &&
           memcmp(&policy, &previous, sizeof policy) == 0);
    _ble_cfg_game = false;
    const uint8_t legacy_pair[] = {BLE_CFG_TO_PAD_PAIR};
    assert(_secure_retiring_conn == 1);
    assert(_ble_cfg_rx_write(1, 0, NULL, 0, legacy_pair, sizeof legacy_pair, 0) ==
           FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    floss_le_evt_t ended = {.type = FLOSS_LE_EVT_DISCONNECTED, .handle = 1};
    _ble_cfg_le_event(&ended, NULL);
    assert(_secure_retiring_conn == 0xFFFFu);
    floss_le_evt_t hhl_link = {.type = FLOSS_LE_EVT_CONNECTED, .handle = 2};
    _ble_cfg_le_event(&hhl_link, NULL);
    assert(_ble_cfg_rx_write(2, 0, NULL, 0, legacy_pair, sizeof legacy_pair, 0) == 0);
    assert(_ble_cfg_code_wanted);
    _ble_cfg_allow(true);
    uint8_t vendor_extension[] = {BLE_CFG_TO_PAD_DATA, 0xB2u, 1u, 0u};
    for (uint8_t id = 0xB2u; id <= 0xB7u; ++id)
    {
        vendor_extension[1] = id;
        assert(_ble_cfg_rx_write(2, 0, NULL, 0, vendor_extension,
                                 sizeof vendor_extension, 0) == FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    }
    const uint8_t hhl_read[] = {BLE_CFG_TO_PAD_DATA, WEBUSB_ID_READ_CONFIG_BLOCK, 0u};
    assert(_ble_cfg_rx_write(2, 0, NULL, 0, hhl_read, sizeof hhl_read, 0) == 0);
    assert(_ble_cfg_rx_head != _ble_cfg_rx_tail);

    _secure_mode = true;
    _secure_conn = 1;
    _secure_bond_confirmed = false;
    bonded.bonded = false;
    _secure_smp_event(&bonded, NULL);
    assert(_secure_close && !_secure_bond_confirmed);
    _secure_close = false;
    bonded.type = FLOSS_SMP_EVT_SECURITY_CHANGED;
    bonded.level = 4;
    _secure_smp_event(&bonded, NULL);
    assert(_secure_bond_confirmed);
    bonded.level = 2;
    _secure_smp_event(&bonded, NULL);
    assert(_secure_close && !_secure_bond_confirmed);
    _secure_close = false;
    bonded.type = FLOSS_SMP_EVT_SECURITY_CHANGED;
    bonded.level = 4;
    _secure_smp_event(&bonded, NULL);
    assert(_secure_bond_confirmed);
    bonded.type = FLOSS_SMP_EVT_PAIRING_STARTED;
    _secure_smp_event(&bonded, NULL);
    assert(!_secure_bond_confirmed && !_secure_channel.session.active);

    // Deterministic malformed-frame campaign through the production GATT
    // callback. Only exact in-sequence PINGs may advance the session, and no
    // secure frame may enter the manufacturer's WebUSB receive queue.
    _secure_mode = true;
    _secure_close = false;
    _secure_conn = 1;
    _secure_active_smp = policy;
    _secure_smp_saved = true;
    _secure_bond_confirmed = true;
    _secure_link_epoch = 11;
    _ble_cfg_allow(false);
    _ble_cfg_game = false;
    security_level = 4;
    _ble_cfg_rx_head = _ble_cfg_rx_tail = 0;
    gcu_secure_channel_close(&_secure_channel);
    nonce[0] = 1; // This separate malformed-frame session uses the original fixture nonce.
    assert(gcu_secure_channel_open(&_secure_channel, 1, 11, 0x0807060504030201ULL,
                                   now_us, false, false));
    gcu_secure_channel_security(&_secure_channel, 1, 11, 4);
    uint8_t identity[14] = {1, GCU_SECURE_OP_IDENTITY};
    memcpy(identity + 2, nonce, sizeof nonce);
    identity[10] = 1;
    assert(_secure_rx_write(1, 0, NULL, 0, identity, sizeof identity, 0) == 0);
    uint8_t identity_reply[BLE_SECURE_IDENTITY_LEN] = {0};
    assert(_secure_reply_read(1, 0, NULL, 0, identity_reply, sizeof identity_reply) ==
           BLE_SECURE_IDENTITY_LEN);
    assert(memcmp(identity_reply, identity, sizeof identity) == 0);
    uint32_t reported_rp = (uint32_t)identity_reply[14] |
                           (uint32_t)identity_reply[15] << 8 |
                           (uint32_t)identity_reply[16] << 16 |
                           (uint32_t)identity_reply[17] << 24;
    assert(reported_rp == FIRMWARE_VERSION_TIMESTAMP);
    assert(reported_rp != 0u);
    assert(identity_reply[18] == 0x05u && identity_reply[19] == 0xB0u);
    ack_reply(1);
    identity[10] = 3;
    assert(_secure_rx_write(1, 0, NULL, 0, identity, sizeof identity, 0) == 0);
    assert(_secure_reply_read(1, 0, NULL, 0, identity_reply, sizeof identity_reply) ==
           BLE_SECURE_IDENTITY_LEN);
    assert(memcmp(identity_reply, identity, sizeof identity) == 0);
    assert(_secure_rx_write(1, 0, NULL, 0, identity, sizeof identity, 0) ==
           FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    ack_reply(3);
    uint8_t malformed_identity[15] = {0};
    memcpy(malformed_identity, identity, sizeof identity);
    malformed_identity[10] = 5;
    malformed_identity[14] = 1;
    assert(_secure_rx_write(1, 0, NULL, 0, malformed_identity,
                            sizeof malformed_identity, 0) == FLOSS_ATT_ERR_INVALID_VALUE_LEN);
    assert(_secure_channel.next_sequence == 5);
    uint32_t random = 0x8d3f12c7u;
    uint8_t frame[80];
    for (unsigned iteration = 0; iteration < 50000; ++iteration)
    {
        uint32_t before_sequence = _secure_channel.next_sequence;
        uint16_t size = (uint16_t)(random % (sizeof frame + 1u));
        for (unsigned j = 0; j < sizeof frame; ++j)
        {
            random ^= random << 13;
            random ^= random >> 17;
            random ^= random << 5;
            frame[j] = (uint8_t)random;
        }
        if (iteration % 1000u == 0)
        {
            size = 14;
            frame[0] = 1;
            frame[1] = GCU_SECURE_OP_PING;
            memcpy(&frame[2], nonce, sizeof nonce);
            for (unsigned j = 0; j < 4; ++j)
                frame[10 + j] = (uint8_t)(before_sequence >> (8u * j));
        }
        uint8_t status = _secure_rx_write(1, 0, NULL, 0, frame, size, 0);
        if (iteration % 1000u == 0)
        {
            assert(status == 0);
            assert(_secure_channel.next_sequence == before_sequence + 1u);
            assert(_secure_reply_read(1, 0, NULL, 0, ping_reply, sizeof ping_reply) ==
                   GCU_SECURE_FRAME_HEADER);
            assert(memcmp(ping_reply, frame, GCU_SECURE_FRAME_HEADER) == 0);
            ack_reply(before_sequence);
            assert(_secure_channel.next_sequence == before_sequence + 2u);
        }
        else
        {
            assert(status != 0);
            assert(_secure_channel.next_sequence == before_sequence);
        }
        assert(_ble_cfg_rx_head == _ble_cfg_rx_tail);
    }
    // Exercise the exact full-settings probe order against the compiled
    // production callback, including the 2,048-byte final block. No flash.
    test_config_size = test_block_sizes[CFG_BLOCK_GAMEPAD];
    unsigned settings_chunks = 0;
    for (unsigned pass = 0; pass < 2; ++pass)
        for (uint8_t block = 0; block < CFG_BLOCK_MAX; ++block)
        {
            uint32_t size = test_block_sizes[block];
            for (uint32_t offset = 0; offset < size; offset += 32u)
            {
                uint8_t part = (uint8_t)(offset / 32u);
                uint8_t count = (uint8_t)(size - offset < 32u ? size - offset : 32u);
                read_config_chunk(block, part, 0u, count);
                ++settings_chunks;
            }
        }
    assert(settings_chunks == 240u);
    // A guarded native edit sends B3 only after its fresh private identity
    // and old-value comparisons. The production GATT callback must carry the
    // queued write result and require its exact ACK before the next read.
    suppress_secure_reply = false;
    webusb_set_sink(&_secure_webusb_sink);
    _secure_webusb_session = webusb_session_capture();
    uint8_t turbo_set[22] = {1, GCU_SECURE_OP_WEBUSB};
    uint32_t turbo_sequence = _secure_channel.next_sequence;
    memcpy(turbo_set + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        turbo_set[10 + i] = (uint8_t)(turbo_sequence >> (8u * i));
    memcpy(turbo_set + 14,
           (const uint8_t[]){0xB3u, 1u, 1u, 1u, 2u, 50u, 100u, 0u}, 8);
    assert(_secure_rx_write(1, 0, NULL, 0, turbo_set, sizeof turbo_set, 0) == 0);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 21);
    assert(memcmp(web_reply, turbo_set, GCU_SECURE_FRAME_HEADER) == 0);
    assert(web_reply[14] == 0u && web_reply[15] == 5u);
    assert(memcmp(web_reply + 16, (const uint8_t[]){0xB3u, 1u, 1u, 0u, 1u}, 5) == 0);
    ack_reply(turbo_sequence);
    uint8_t face_set[54] = {1, GCU_SECURE_OP_WEBUSB};
    uint32_t face_sequence = _secure_channel.next_sequence;
    memcpy(face_set + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        face_set[10 + i] = (uint8_t)(face_sequence >> (8u * i));
    memcpy(face_set + 14, (const uint8_t[]){0xB5u, 1u, 1u, 2u}, 4);
    assert(_secure_rx_write(1, 0, NULL, 0, face_set, sizeof face_set, 0) == 0);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 21);
    assert(memcmp(web_reply, face_set, GCU_SECURE_FRAME_HEADER) == 0);
    assert(web_reply[14] == 0u && web_reply[15] == 5u);
    assert(memcmp(web_reply + 16, (const uint8_t[]){0xB5u, 1u, 1u, 0u, 2u}, 5) == 0);
    ack_reply(face_sequence);
    uint8_t rgb_threshold_set[18] = {1, GCU_SECURE_OP_WEBUSB};
    uint32_t rgb_threshold_sequence = _secure_channel.next_sequence;
    memcpy(rgb_threshold_set + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        rgb_threshold_set[10 + i] = (uint8_t)(rgb_threshold_sequence >> (8u * i));
    memcpy(rgb_threshold_set + 14, (const uint8_t[]){0xB4u, 1u, 6u, 25u}, 4);
    assert(_secure_rx_write(1, 0, NULL, 0, rgb_threshold_set,
                            sizeof rgb_threshold_set, 0) == 0);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_RESOURCES);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 21);
    assert(memcmp(web_reply, rgb_threshold_set, GCU_SECURE_FRAME_HEADER) == 0);
    assert(web_reply[14] == 0u && web_reply[15] == 5u);
    assert(memcmp(web_reply + 16,
                  (const uint8_t[]){0xB4u, 1u, 6u, 0u, 25u}, 5) == 0);
    ack_reply(rgb_threshold_sequence);
    uint32_t rejected_profile_sequence = _secure_channel.next_sequence;
    uint8_t invalid_profile[18] = {1, GCU_SECURE_OP_WEBUSB};
    memcpy(invalid_profile + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        invalid_profile[10 + i] = (uint8_t)(rejected_profile_sequence >> (8u * i));
    memcpy(invalid_profile + 14, (const uint8_t[]){0xB6u, 1u, 4u, 0xffu}, 4);
    assert(_secure_rx_write(1, 0, NULL, 0, invalid_profile,
                            sizeof invalid_profile, 0) == FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    assert(_secure_channel.next_sequence == rejected_profile_sequence);
    uint8_t profile_read[18] = {1, GCU_SECURE_OP_WEBUSB};
    uint32_t profile_read_sequence = _secure_channel.next_sequence;
    memcpy(profile_read + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        profile_read[10 + i] = (uint8_t)(profile_read_sequence >> (8u * i));
    memcpy(profile_read + 14, (const uint8_t[]){0xB6u, 1u, 2u, 0xffu}, 4);
    assert(_secure_rx_write(1, 0, NULL, 0, profile_read, sizeof profile_read, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 27);
    assert(memcmp(web_reply, profile_read, GCU_SECURE_FRAME_HEADER) == 0);
    assert(web_reply[14] == 0u && web_reply[15] == 11u &&
           memcmp(web_reply + 16,
                  (const uint8_t[]){0xB6u, 1u, 2u, 0xffu, 0u, 65u}, 6) == 0);
    ack_reply(profile_read_sequence);
    for (unsigned pass = 0; pass < 2u; ++pass)
    {
        uint8_t profile_info[17] = {1, GCU_SECURE_OP_WEBUSB};
        const uint32_t info_sequence = _secure_channel.next_sequence;
        memcpy(profile_info + 2, nonce, sizeof nonce);
        for (unsigned i = 0; i < 4; ++i)
            profile_info[10 + i] = (uint8_t)(info_sequence >> (8u * i));
        memcpy(profile_info + 14, (const uint8_t[]){WEBUSB_ID_PROFILE, 0u, 0u}, 3);
        assert(_secure_rx_write(1, 0, NULL, 0, profile_info,
                                sizeof profile_info, 0) == 0);
        _secure_task(now_us, &quiet);
        assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 46);
        assert(memcmp(web_reply, profile_info, GCU_SECURE_FRAME_HEADER) == 0);
        assert(web_reply[14] == 0u && web_reply[15] == 30u &&
               memcmp(web_reply + 16,
                      (const uint8_t[]){WEBUSB_ID_PROFILE, 0u, 1u, 4u, 2u, 0u}, 6) == 0);
        ack_reply(info_sequence);
    }
    uint8_t profile_begin[32] = {1, GCU_SECURE_OP_WEBUSB};
    uint32_t profile_begin_sequence = _secure_channel.next_sequence;
    memcpy(profile_begin + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        profile_begin[10 + i] = (uint8_t)(profile_begin_sequence >> (8u * i));
    memcpy(profile_begin + 14,
           (const uint8_t[]){0xB7u, 1u, 0u, 2u, 1u, 0u, 0u, 0u,
                             65u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u}, 18);
    assert(_secure_rx_write(1, 0, NULL, 0, profile_begin,
                            sizeof profile_begin, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 26);
    assert(memcmp(web_reply, profile_begin, GCU_SECURE_FRAME_HEADER) == 0);
    assert(web_reply[14] == 0u && web_reply[15] == 10u &&
           memcmp(web_reply + 16,
                  (const uint8_t[]){0xB7u, 1u, 0u, 0u, 2u, 0u, 1u, 0u, 0u, 0u}, 10) == 0);
    ack_reply(profile_begin_sequence);
    uint8_t profile_chunk[25] = {1, GCU_SECURE_OP_WEBUSB};
    uint32_t profile_chunk_sequence = _secure_channel.next_sequence;
    memcpy(profile_chunk + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        profile_chunk[10 + i] = (uint8_t)(profile_chunk_sequence >> (8u * i));
    memcpy(profile_chunk + 14,
           (const uint8_t[]){0xB7u, 1u, 1u, 2u, 1u, 0u, 0u, 0u, 0u, 1u, 0xA5u}, 11);
    assert(_secure_rx_write(1, 0, NULL, 0, profile_chunk,
                            sizeof profile_chunk, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 26);
    assert(memcmp(web_reply + 16,
                  (const uint8_t[]){0xB7u, 1u, 1u, 0u, 2u, 1u, 1u, 0u, 0u, 0u}, 10) == 0);
    ack_reply(profile_chunk_sequence);
    uint8_t profile_commit[22] = {1, GCU_SECURE_OP_WEBUSB};
    uint32_t profile_commit_sequence = _secure_channel.next_sequence;
    memcpy(profile_commit + 2, nonce, sizeof nonce);
    for (unsigned i = 0; i < 4; ++i)
        profile_commit[10 + i] = (uint8_t)(profile_commit_sequence >> (8u * i));
    memcpy(profile_commit + 14,
           (const uint8_t[]){0xB7u, 1u, 2u, 2u, 1u, 0u, 0u, 0u}, 8);
    assert(_secure_rx_write(1, 0, NULL, 0, profile_commit,
                            sizeof profile_commit, 0) == 0);
    _secure_task(now_us, &quiet);
    assert(_secure_reply_read(1, 0, NULL, 0, web_reply, sizeof web_reply) == 26);
    assert(memcmp(web_reply + 16,
                  (const uint8_t[]){0xB7u, 1u, 2u, 0u, 2u, 0u, 1u, 0u, 0u, 0u}, 10) == 0);
    ack_reply(profile_commit_sequence);
    uint32_t final_sequence = _secure_channel.next_sequence;
    memset(frame, 0, sizeof frame);
    frame[0] = 1;
    frame[1] = GCU_SECURE_OP_PING;
    memcpy(&frame[2], nonce, sizeof nonce);
    for (unsigned j = 0; j < 4; ++j)
        frame[10 + j] = (uint8_t)(final_sequence >> (8u * j));
    assert(_secure_rx_write(1, 0, NULL, 0, frame, 14, 0) == 0);
    now_us = 100 + GCU_SECURE_SESSION_US;
    assert(_secure_reply_read(1, 0, NULL, 0, ping_reply, sizeof ping_reply) ==
           -FLOSS_ATT_ERR_INSUFFICIENT_AUTHEN);
    assert(!_secure_channel.session.active);
    assert(!_secure_reply_pending);
    now_us = 100;
    assert(gcu_secure_channel_open(&_secure_channel, 1, 11, 0x0807060504030201ULL,
                                   now_us, false, false));
    gcu_secure_channel_security(&_secure_channel, 1, 11, 4);
    frame[10] = 1;
    frame[11] = frame[12] = frame[13] = 0;
    assert(_secure_rx_write(1, 0, NULL, 0, frame, 14, 0) == 0);
    assert(_secure_reply_pending);
    bonded.type = FLOSS_SMP_EVT_PAIRING_STARTED;
    bonded.handle = 1;
    _secure_smp_event(&bonded, NULL);
    assert(!_secure_reply_pending && !_secure_bond_confirmed);
    _secure_exit(false);
    assert(!_secure_reply_pending);

    // A second central can connect before the first is fully torn down.
    // Reject that link without replacing the authenticated session handle.
    _secure_mode = true;
    _secure_conn = 1;
    _ble_cfg_conn = 1;
    _secure_active_smp = policy;
    _secure_smp_saved = true;
    unsigned before_disconnections = disconnections;
    floss_le_evt_t extra_link = {.type = FLOSS_LE_EVT_CONNECTED, .handle = 2};
    tracked_extra = 2;
    _ble_cfg_le_event(&extra_link, NULL);
    assert(disconnections == before_disconnections + 1u);
    assert(last_disconnected == 2 && _secure_rejected_conn == 2 &&
           _secure_conn == 1 && _ble_cfg_conn == 1);
    assert(!_secure_close);
    disconnect_result = FLOSS_ERR_BUSY;
    _secure_mode_since = now_us;
    mapper_input_s no_buttons = {0};
    _secure_task(now_us + BLE_SECURE_REJECT_RETRY_US, &no_buttons);
    assert(disconnections == before_disconnections + 2u &&
           last_disconnected == 2 && _secure_rejected_conn == 2);
    disconnect_result = FLOSS_OK;
    _secure_task(now_us + 2u * BLE_SECURE_REJECT_RETRY_US, &no_buttons);
    assert(disconnections == before_disconnections + 3u && _secure_rejected_conn == 2);
    floss_le_evt_t extra_ended = {.type = FLOSS_LE_EVT_DISCONNECTED, .handle = 2};
    _ble_cfg_le_event(&extra_ended, NULL);
    tracked_extra = 0xFFFFu;
    assert(_secure_rejected_conn == 0xFFFFu && _secure_conn == 1);
    _secure_task(now_us + 3u * BLE_SECURE_REJECT_RETRY_US, &no_buttons);
    assert(disconnections == before_disconnections + 3u);

    // A mode cannot be reopened while a rejected link still occupies the
    // second FLOSS slot; the hold starts only after its disconnect event.
    _secure_mode = false;
    _secure_conn = _ble_cfg_conn = 0xFFFFu;
    _secure_rejected_conn = tracked_extra = 2;
    uint64_t retry_time = now_us + 4u * BLE_SECURE_REJECT_RETRY_US;
    _secure_reject_last_us = retry_time;
    mapper_input_s chord_input = {0};
    chord_input.presses[INPUT_CODE_HOME] = 1;
    chord_input.presses[INPUT_CODE_START] = 1;
    chord_input.presses[INPUT_CODE_SELECT] = 1;
    _secure_task(retry_time, &chord_input);
    assert(!_secure_mode && !_secure_hold_since);
    _ble_cfg_le_event(&extra_ended, NULL);
    tracked_extra = 0xFFFFu;
    _secure_task(retry_time + 1u, &chord_input);
    assert(!_secure_mode);
    _secure_task(retry_time + 1u + BLE_SECURE_HOLD_US, &chord_input);
    assert(_secure_mode);

    // Another mode can own FLOSS's global SMP policy. The secure service
    // must reject requests and close without restoring an obsolete snapshot.
    _secure_conn = _ble_cfg_conn = 1;
    _secure_bond_confirmed = true;
    security_level = 4;
    floss_smp_config_t external_policy = policy;
    external_policy.pairable = false;
    external_policy.io_capability = FLOSS_SMP_IO_NO_INPUT_NO_OUTPUT;
    assert(floss_smp_set_config(&external_policy) == FLOSS_OK);
    assert(!_secure_policy_owned());
    assert(_secure_nonce_read(1, 0, NULL, 0, readback, sizeof readback) ==
           -FLOSS_ATT_ERR_READ_NOT_PERMITTED);
    assert(_secure_rx_write(1, 0, NULL, 0, ping, sizeof ping, 0) ==
           FLOSS_ATT_ERR_WRITE_NOT_PERMITTED);
    assert(_secure_close);
    gcu_passkey_input_start(&_secure_passkey, 1, retry_time, 0);
    mapper_input_s cancel_input = {0};
    cancel_input.presses[INPUT_CODE_HOME] = 1;
    unsigned before_passkey = passkey_replies;
    _secure_task(retry_time + 2u + BLE_SECURE_HOLD_US, &cancel_input);
    assert(!_secure_mode && !_secure_smp_saved);
    assert(!_secure_passkey.active && passkey_replies == before_passkey);
    assert(_secure_policy_equal(&policy, &external_policy));
    // A queued settings command must not run after another transport takes
    // the sink, even if the GATT connection has not closed yet.
    webusb_set_sink(&_secure_webusb_sink);
    _secure_webusb_session = webusb_session_capture();
    _secure_mode = true;
    _secure_conn = 1;
    _secure_active_smp = policy;
    _secure_previous_smp = policy;
    _secure_smp_saved = true;
    _secure_command_queued = true;
    _secure_command_len = 3;
    memcpy(_secure_command, (const uint8_t[]){0xB4u, 1u, 2u}, 3);
    unsigned before_dispatch = secure_config_packets;
    webusb_set_sink(&replacement_sink);
    _secure_task(retry_time + 3u + BLE_SECURE_HOLD_US, &no_buttons);
    assert(!_secure_mode && !_secure_command_queued);
    assert(secure_config_packets == before_dispatch);
    assert(test_sink == &replacement_sink);
    unsigned before_stream_stop = stream_stops;
    // A late close from an old secure link cannot release a new claim that
    // happens to reuse the same static sink pointer.
    webusb_set_sink(&_secure_webusb_sink);
    _secure_webusb_session = webusb_session_capture();
    webusb_set_sink(&_secure_webusb_sink);
    _secure_mode = true;
    _secure_conn = 1;
    _secure_exit(false);
    assert(test_sink == &_secure_webusb_sink);
    assert(stream_stops == before_stream_stop);
    webusb_session_s late_reply = webusb_session_capture();
    webusb_set_sink(&_secure_webusb_sink); // Same sink object, new link.
    _secure_webusb_session = webusb_session_capture();
    _secure_reply_pending = true;
    _secure_command_waiting = true;
    _secure_reply_len = 0;
    const uint8_t current_reply[] = {0xB4u, 1u, 0u};
    assert(!_secure_sink_send_session(late_reply, current_reply, sizeof current_reply));
    assert(_secure_reply_len == 0);
    assert(_secure_sink_send_session(_secure_webusb_session, current_reply,
                                     sizeof current_reply));
    _secure_mode = true;
    _secure_conn = 1;
    _secure_exit(false);
    assert(test_sink == NULL && stream_stops == before_stream_stop + 1u);
    webusb_set_sink(NULL);
    // A static BLE sink is reused after reconnect. Input admitted for its
    // previous generation must not notify the new central.
    _ble_cfg_conn = 1u;
    _ble_cfg_out_head = _ble_cfg_out_tail = 0u;
    _ble_cfg_update_receiving = false;
    _ble_cfg_allow(true);
    input_can_send = true;
    const uint8_t input_packet[64] = {WEBUSB_INPUT_RAW};
    webusb_session_s input_ticket = webusb_session_capture();
    assert(_ble_cfg_sink_send_input_session(input_ticket, input_packet, sizeof input_packet));
    assert(input_notifies == 1u && last_input_conn == 1u);
    webusb_set_sink(&_ble_cfg_sink);
    assert(!_ble_cfg_sink_send_input_session(input_ticket, input_packet, sizeof input_packet));
    assert(input_notifies == 1u);
    input_ticket = webusb_session_capture();
    input_handoff_during_fresh = true;
    (void)_ble_cfg_sink_send_input_session(input_ticket, input_packet, sizeof input_packet);
    assert(input_notifies == 1u && _ble_cfg_conn == 2u);
    input_can_send = false;
    _ble_cfg_allow(false);
    webusb_set_sink(NULL);
    return 0;
}
