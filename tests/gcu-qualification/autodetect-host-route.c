// Production HHL Auto ordering joined to the production optional Switch host
// availability decision. The radio page itself is tested separately.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "hal/record_hal.h"
#include "settings_shared_types.h"
#include "utilities/console_hosts.h"

typedef enum {
    CORE_REPORTFORMAT_UNDEFINED = -1,
    CORE_REPORTFORMAT_SWPRO = 0,
    CORE_REPORTFORMAT_SINPUT = 6,
    CORE_REPORTFORMAT_WII = 7,
} core_reportformat_t;
typedef enum {
    GAMEPAD_TRANSPORT_BLUETOOTH = 4,
    GAMEPAD_TRANSPORT_DONGLE = 5,
} gamepad_transport_t;
typedef enum {
    PHASE_OFF = 0, PHASE_N64, PHASE_WIRED, PHASE_DONGLE,
    PHASE_BT_HOST, PHASE_BT, PHASE_DONE,
} phase_t;
typedef enum { NEXT_NONE, NEXT_HOST, NEXT_DONGLE } next_t;

#define HOJA_GCU_R4K_HOST_MANUAL 1
#define HOJA_GCU_R4K_HOST_AUTO 1
#define HOJA_BT_USES_FLOSS 1
#define AUTODETECT_DONGLE 1
#define BOOT_TIMELINE(phase, detail) ((void)0)
#define TL_PHASE 0

static gamepadConfig_s gamepad;
static switchpairConfig_s switchpair;
static gamepadConfig_s *gamepad_config = &gamepad;
static switchpairConfig_s *switchpair_config = &switchpair;
static struct {
    uint32_t magic;
    uint16_t version;
    uint8_t count, selected;
    console_host_s hosts[CONSOLE_HOSTS_MAX];
} record;
_Static_assert(sizeof record == 120, "host record layout drifted");

static volatile phase_t _phase;
static volatile bool _confirmed, _switch_pending;
static bool _phase_started, _walking, _dongle_heard, _listen_open;
static core_reportformat_t _switch_format, _fallback_format;
static gamepad_transport_t _switch_transport;
static phase_t _fallback_phase;
static uint8_t _order[AUTO_HOST_COUNT], _order_len, _order_next, _order_at;

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    if (len) *len = 0;
    if (id != RECORD_HAL_ID_CONSOLE_HOSTS || !record.magic) return NULL;
    if (len) *len = sizeof record;
    return (const uint8_t *)&record;
}
bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{ (void)id; (void)parts; (void)count; return false; }

#include "generated-hal-host-paired.inc"
#include "generated-autodetect-host-route.inc"

static void reset(void)
{
    memset(&gamepad, 0, sizeof gamepad);
    memset(&switchpair, 0, sizeof switchpair);
    memset(&record, 0, sizeof record);
    record.magic = 0x54534F48u;
    record.version = 1;
    record.selected = CONSOLE_HOSTS_AUTO;
    _phase = PHASE_OFF;
    _confirmed = _switch_pending = false;
    _phase_started = _walking = _dongle_heard = _listen_open = false;
    _order_len = _order_next = 0;
    _order_at = 0xFF;
}
static void secondary(void)
{
    record.count = 1;
    memset(record.hosts[0].host_mac, 0xA1, 6);
    memset(record.hosts[0].link_key, 0xB2, 16);
}
static core_reportformat_t start_auto(void)
{
    core_reportformat_t format = CORE_REPORTFORMAT_UNDEFINED;
    gamepad_transport_t transport = GAMEPAD_TRANSPORT_DONGLE;
    phase_t phase = PHASE_OFF;
    _wireless_plan(CORE_REPORTFORMAT_UNDEFINED, &format, &transport, &phase);
    assert(transport == GAMEPAD_TRANSPORT_BLUETOOTH);
    _phase = phase;
    return format;
}
static core_reportformat_t next_after_failure(void)
{
    assert(autodetect_bt_calling());
    autodetect_bt_call_result(false);
    assert(_switch_pending);
    core_reportformat_t format = CORE_REPORTFORMAT_UNDEFINED;
    gamepad_transport_t transport = GAMEPAD_TRANSPORT_DONGLE;
    assert(autodetect_take_switch(&format, &transport));
    assert(transport == GAMEPAD_TRANSPORT_BLUETOOTH);
    return format;
}

int main(void)
{
    reset();
    secondary();
    memset(gamepad.host_mac_wii, 0x22, 6);
    memset(gamepad.host_mac_sinput, 0x33, 6);
    assert(start_auto() == CORE_REPORTFORMAT_SWPRO);
    assert(_phase == PHASE_BT_HOST);
    assert(next_after_failure() == CORE_REPORTFORMAT_WII);
    assert(_phase == PHASE_BT_HOST);
    assert(next_after_failure() == CORE_REPORTFORMAT_SINPUT);
    assert(_phase == PHASE_BT_HOST);
    assert(next_after_failure() == CORE_REPORTFORMAT_SINPUT);
    assert(_phase == PHASE_DONE);

    reset();
    secondary();
    assert(start_auto() == CORE_REPORTFORMAT_SWPRO);
    autodetect_bt_call_result(true);
    assert(_confirmed && _phase == PHASE_DONE && !_switch_pending);

    reset();
    secondary();
    record.selected = 0;
    assert(start_auto() == CORE_REPORTFORMAT_SWPRO);

    reset();
    secondary();
    record.version = 2;
    memset(gamepad.host_mac_wii, 0x22, 6);
    assert(start_auto() == CORE_REPORTFORMAT_WII);

    reset();
    secondary();
    memset(gamepad.host_mac_wii, 0x22, 6);
    gamepad.auto_order_version = AUTO_ORDER_VERSION;
    gamepad.auto_wireless_order[0] = AUTO_HOST_WII;
    gamepad.auto_wireless_order[1] = AUTO_HOST_SWITCH;
    gamepad.auto_wireless_order[2] = AUTO_HOST_DONGLE;
    gamepad.auto_wireless_order[3] = AUTO_HOST_STEAM;
    assert(start_auto() == CORE_REPORTFORMAT_WII);
    assert(next_after_failure() == CORE_REPORTFORMAT_SWPRO);

    reset();
    secondary();
    memset(gamepad.host_mac_wii, 0x22, 6);
    gamepad.auto_order_version = AUTO_ORDER_VERSION;
    gamepad.auto_wireless_order[0] = AUTO_HOST_SWITCH | AUTO_HOST_OFF;
    gamepad.auto_wireless_order[1] = AUTO_HOST_WII;
    gamepad.auto_wireless_order[2] = AUTO_HOST_DONGLE;
    gamepad.auto_wireless_order[3] = AUTO_HOST_STEAM;
    assert(start_auto() == CORE_REPORTFORMAT_WII);

    reset();
    assert(start_auto() == CORE_REPORTFORMAT_SINPUT);
    assert(_phase == PHASE_DONE);
    puts("production HHL Auto order and optional Switch host availability passed");
    return 0;
}
