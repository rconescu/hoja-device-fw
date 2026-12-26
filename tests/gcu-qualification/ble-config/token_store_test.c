#include <assert.h>
#include <string.h>

// Exercise the production pairing path, including the notification sent after a
// six-button code. Unused hardware paths are removed by the host linker's GC.
#include "../../../library/HOJA-LIB-RP2040/src/hal/rp2040/ble_config.c"

static uint8_t stored[BLE_CFG_TOKENS][BLE_CFG_TOKEN_LEN];
static bool fail_write;
static uint8_t last_frame[BLE_CFG_FRAME_MAX];
static uint16_t last_len;
static unsigned paired_frames;
static unsigned stopped_frames;
inputInfoStatic_s input_static;

int floss_hal_store_read(uint16_t key, void *buf, uint16_t len)
{
    assert(key == BLE_CFG_STORE_KEY && len == sizeof(stored));
    memcpy(buf, stored, len);
    return len;
}

floss_err_t floss_hal_store_write(uint16_t key, const void *buf, uint16_t len)
{
    assert(key == BLE_CFG_STORE_KEY && len == sizeof(stored));
    if (fail_write)
        return FLOSS_ERR_IO;
    memcpy(stored, buf, len);
    return FLOSS_OK;
}

floss_err_t floss_gatt_notify(uint16_t conn, uint16_t handle, const uint8_t *data, uint16_t len)
{
    assert(conn == 1 && handle == 2 && len <= sizeof(last_frame));
    memcpy(last_frame, data, len);
    last_len = len;
    paired_frames += data[0] == BLE_CFG_TO_APP_PAIRED;
    stopped_frames += data[0] == BLE_CFG_TO_APP_CODE_STATE && len == 3 &&
                      data[2] == BLE_CFG_CODE_STATE_TIMEOUT;
    return FLOSS_OK;
}

uint32_t sys_hal_random(void) { return 0xA5B6C7D8u; }
uint64_t sys_hal_now_us(void) { return 1000; }
void mapper_hold_neutral(bool hold) { (void)hold; }
bool floss_hci_acl_can_send_fresh(uint16_t handle, uint8_t max_inflight)
{
    (void)handle;
    (void)max_inflight;
    return false;
}
const floss_le_link_t *floss_le_link(uint16_t handle) { (void)handle; return NULL; }
const webusb_sink_s *webusb_get_sink(void) { return NULL; }
void webusb_set_sink(const webusb_sink_s *sink) { (void)sink; }

static void enter_code(bool storage_fails)
{
    mapper_input_s input = {0};
    _ble_cfg_conn = 1;
    _ble_cfg_tx_handle = 2;
    _ble_cfg_entering = true;
    _ble_cfg_code_until = 2000;
    _ble_cfg_code_pos = 0;
    _ble_cfg_held = 0;
    fail_write = storage_fails;
    for (unsigned i = 0; i < BLE_CFG_CODE_LEN; ++i)
        _ble_cfg_code[i] = INPUT_CODE_SOUTH;
    for (unsigned i = 0; i < BLE_CFG_CODE_LEN; ++i)
    {
        input.presses[INPUT_CODE_SOUTH] = 1;
        _ble_cfg_code_task(1000, &input);
        input.presses[INPUT_CODE_SOUTH] = 0;
        _ble_cfg_code_task(1000, &input);
    }
    assert(!_ble_cfg_entering);
}

int main(void)
{
    enter_code(true);
    assert(paired_frames == 0 && stopped_frames == 1);
    assert(!_ble_cfg_allowed && !_ble_cfg_token_known((uint8_t[16]){
        0xD8, 0xC7, 0xB6, 0xA5, 0xD8, 0xC7, 0xB6, 0xA5,
        0xD8, 0xC7, 0xB6, 0xA5, 0xD8, 0xC7, 0xB6, 0xA5}));
    enter_code(false);
    assert(paired_frames == 1 && stopped_frames == 1);
    assert(last_len == 17 && last_frame[0] == BLE_CFG_TO_APP_PAIRED);
    assert(_ble_cfg_allowed && _ble_cfg_token_known(&last_frame[1]));
    return 0;
}
