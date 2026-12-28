// Execute the production automatic-start decision with the production host
// planner. Radio paging and timing are observable shims, not RF emulation.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "floss/floss.h"
#include "hal/record_hal.h"
#include "utilities/console_hosts.h"

#define CORE_REPORTFORMAT_SWPRO 1
#define CORE_REPORTFORMAT_SINPUT 2
#define CORE_REPORTFORMAT_WII 3
typedef int core_reportformat_t;
#define HOJA_GCU_R4K_HOST_AUTO 1
#define HOJA_GCU_R4K_HOST_MANUAL 1
#define BT_HAL_HOST_PAGE_US 7000000u
#define BT_HAL_HOST_CANCEL_POLL_US 250000u
#define BT_HAL_HOST_CANCEL_POLLS 20u
#define BT_HAL_NO_HANDLE 0xFFFFu
typedef struct { uint8_t host_mac_switch[6], host_mac_sinput[6], host_mac_wii[6]; } gamepad_config_s;
typedef struct { uint8_t link_key[16]; } switchpair_config_s;
static gamepad_config_s gamepad;
static switchpair_config_s switchpair;
static gamepad_config_s *gamepad_config = &gamepad;
static switchpair_config_s *switchpair_config = &switchpair;
static struct {
    uint32_t magic;
    uint16_t version;
    uint8_t count, selected;
    console_host_s hosts[CONSOLE_HOSTS_MAX];
} host_record;
_Static_assert(sizeof host_record == 120, "host fixture layout drifted");
static bool _pairing_mode, _cfg_hold, _shutdown_pending, _host_sweeping, _connected;
static bool _host_canceling, _host_last_valid, _host_page_timer_ready;
static uint8_t _host_page_count, _host_page_index, _host_cancel_polls;
static console_host_s _host_pages[CONSOLE_HOSTS_ATTEMPTS_MAX];
static console_host_s _host_last;
static floss_timer_t _host_page_timer;
static floss_timer_t _call_timer;
static uint16_t _call_handle = BT_HAL_NO_HANDLE;
static unsigned pages, timer_starts, disconnects, discoverable_calls, bond_adds, connects;
static unsigned acl_disconnects, call_timer_stops;
static bool sticky_disconnect, first_page_fails;
static bool auto_calling, auto_result;
static unsigned auto_completions;
static int current_mode = CORE_REPORTFORMAT_SWPRO;
static floss_hid_state_t hid_state = FLOSS_HID_STATE_IDLE;
static console_host_s last_page;
static floss_bond_t bond;
static bool bond_present, bond_add_fails;
static floss_addr_t connected_addr;

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    if (len) *len = 0;
    if (id != RECORD_HAL_ID_CONSOLE_HOSTS || !host_record.magic)
        return NULL;
    if (len) *len = sizeof host_record;
    return (const uint8_t *)&host_record;
}
bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{ (void)id; (void)parts; (void)count; return false; }
static bool autodetect_bt_calling(void) { return auto_calling; }
static void _bt_hal_call_done(bool connected)
{ ++auto_completions; auto_result = connected; auto_calling = false; }
static int core_current_reportformat(void) { return current_mode; }
static void _bt_hal_addr_from_hoja(const uint8_t *mac, floss_addr_t *addr)
{ for (unsigned i = 0; i < 6; ++i) addr->b[i] = mac[5u - i]; }
static void _bt_hal_reverse_bytes(const uint8_t *in, uint8_t *out, size_t n)
{ for (size_t i = 0; i < n; ++i) out[i] = in[n - 1u - i]; }
const floss_bond_t *floss_gap_bond_find(const floss_addr_t *addr)
{ return bond_present && memcmp(addr->b, bond.addr.b, 6) == 0 ? &bond : NULL; }
floss_err_t floss_gap_bond_add(const floss_addr_t *addr, const floss_link_key_t *key)
{
    ++bond_adds;
    if (bond_add_fails) return FLOSS_ERR_IO;
    bond.addr = *addr;
    bond.key = *key;
    bond_present = true;
    return FLOSS_OK;
}
floss_err_t floss_hid_connect(const floss_addr_t *addr)
{ connected_addr = *addr; ++connects; return FLOSS_OK; }
static bool _bt_hal_host_page(const console_host_s *host)
{
    last_page = *host;
    ++pages;
    if (first_page_fails && pages == 1)
        return false;
    hid_state = FLOSS_HID_STATE_CONNECTING;
    return true;
}
static void _bt_hal_set_discoverable(bool enabled)
{ assert(enabled); ++discoverable_calls; }
floss_hid_state_t floss_hid_state(void) { return hid_state; }
floss_err_t floss_hid_disconnect(void)
{
    ++disconnects;
    if (!sticky_disconnect)
        hid_state = FLOSS_HID_STATE_IDLE;
    return FLOSS_OK;
}
floss_err_t floss_gap_disconnect(uint16_t handle, uint8_t reason)
{
    assert(handle != BT_HAL_NO_HANDLE && reason == FLOSS_HCI_ERR_REMOTE_USER_TERMINATED);
    ++acl_disconnects;
    return FLOSS_OK;
}
void floss_timer_stop(floss_timer_t *timer)
{
    assert(timer == &_host_page_timer || timer == &_call_timer);
    if (timer == &_call_timer) ++call_timer_stops;
}
void floss_timer_start(floss_timer_t *timer, uint32_t delay)
{
    assert(timer == &_host_page_timer);
    assert(delay == BT_HAL_HOST_PAGE_US || delay == BT_HAL_HOST_CANCEL_POLL_US);
    ++timer_starts;
}

#include "generated-floss-host-route.inc"

static void reset(void)
{
    memset(&gamepad, 0, sizeof gamepad);
    memset(&switchpair, 0, sizeof switchpair);
    memset(&host_record, 0, sizeof host_record);
    memset(&last_page, 0, sizeof last_page);
    _pairing_mode = _cfg_hold = _shutdown_pending = _connected = false;
    _bt_hal_host_auto_stop();
    pages = timer_starts = disconnects = discoverable_calls = 0;
    bond_adds = connects = acl_disconnects = call_timer_stops = 0;
    _call_handle = BT_HAL_NO_HANDLE;
    bond_present = bond_add_fails = false;
    memset(&bond, 0, sizeof bond);
    memset(&connected_addr, 0, sizeof connected_addr);
    hid_state = FLOSS_HID_STATE_IDLE;
    sticky_disconnect = first_page_fails = false;
    auto_calling = auto_result = false;
    auto_completions = 0;
    current_mode = CORE_REPORTFORMAT_SWPRO;
    host_record.magic = 0x54534F48u;
    host_record.version = 1;
    host_record.selected = CONSOLE_HOSTS_AUTO;
}
static void secondary(void)
{
    host_record.count = 1;
    memset(host_record.hosts[0].host_mac, 0xA1, 6);
    memset(host_record.hosts[0].link_key, 0xB2, 16);
}

int main(void)
{
    reset();
    assert(!transport_bt_host_paired(CORE_REPORTFORMAT_SWPRO));
    memset(gamepad.host_mac_wii, 0x22, 6);
    assert(transport_bt_host_paired(CORE_REPORTFORMAT_WII));
    assert(!transport_bt_host_paired(CORE_REPORTFORMAT_SINPUT));

    reset();
    secondary();
    assert(transport_bt_host_paired(CORE_REPORTFORMAT_SWPRO));
    auto_calling = true;
    assert(_bt_hal_host_auto_begin());
    assert(pages == 1 && _host_sweeping);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(auto_completions == 1 && !auto_result && !auto_calling);
    assert(discoverable_calls == 0 && !_host_sweeping);

    reset();
    secondary();
    memset(gamepad.host_mac_switch, 0x42, 6);
    memset(switchpair.link_key, 0x77, 16);
    auto_calling = true;
    assert(_bt_hal_host_auto_begin());
    assert(_host_page_count == 2 && pages == 1);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(pages == 2 && auto_completions == 0);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(auto_completions == 1 && !auto_result && discoverable_calls == 0);

    reset();
    secondary();
    memset(gamepad.host_mac_switch, 0x42, 6);
    memset(switchpair.link_key, 0x77, 16);
    auto_calling = true;
    assert(_bt_hal_host_auto_begin());
    _call_handle = 0x45; // ACL answered, HID did not.
    _bt_hal_call_timeout(&_call_timer, NULL);
    assert(acl_disconnects == 1 && auto_completions == 0 && _host_canceling);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(pages == 2 && auto_completions == 0 && call_timer_stops >= 1);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(auto_completions == 1 && !auto_result);

    reset();
    secondary();
    host_record.selected = 0;
    assert(transport_bt_host_paired(CORE_REPORTFORMAT_SWPRO));
    auto_calling = true;
    assert(!_bt_hal_host_auto_begin()); // Manual route stays in the existing path.
    assert(pages == 0 && auto_completions == 0);

    reset();
    secondary();
    host_record.version = 2;
    assert(!transport_bt_host_paired(CORE_REPORTFORMAT_SWPRO));
    assert(!_bt_hal_host_auto_begin());

    reset();
    secondary();
    auto_calling = true;
    assert(_bt_hal_host_auto_begin());
    sticky_disconnect = true;
    for (unsigned i = 0; i < BT_HAL_HOST_CANCEL_POLLS; ++i)
        _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(pages == 1 && auto_completions == 1 && !auto_result);
    assert(discoverable_calls == 0 && !_host_sweeping);

    reset();
    secondary();
    assert(_bt_hal_host_auto_begin());
    assert(_host_sweeping && _host_page_count == 1 && pages == 1 && timer_starts == 1);
    assert(memcmp(last_page.host_mac, host_record.hosts[0].host_mac, 6) == 0);

    reset();
    memset(gamepad.host_mac_switch, 0x42, 6);
    memset(switchpair.link_key, 0x77, 16);
    assert(!_bt_hal_host_auto_begin()); // One HHL pair uses the legacy path.
    assert(pages == 0);

    reset();
    secondary();
    memset(gamepad.host_mac_switch, 0x42, 6);
    memset(switchpair.link_key, 0x77, 16);
    assert(_bt_hal_host_auto_begin());
    assert(_host_page_count == 2 && pages == 1);
    assert(memcmp(last_page.host_mac, gamepad.host_mac_switch, 6) == 0);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(disconnects == 1 && pages == 1 && _host_sweeping);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(pages == 2 && _host_sweeping && _host_page_index == 1);
    assert(memcmp(last_page.host_mac, host_record.hosts[0].host_mac, 6) == 0);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(pages == 2 && !_host_sweeping && discoverable_calls == 1);

    reset();
    secondary();
    memset(gamepad.host_mac_switch, 0x42, 6);
    memset(switchpair.link_key, 0x77, 16);
    first_page_fails = true;
    assert(_bt_hal_host_auto_begin());
    assert(pages == 2 && _host_page_index == 1);
    assert(memcmp(last_page.host_mac, host_record.hosts[0].host_mac, 6) == 0);

    reset();
    secondary();
    assert(_bt_hal_host_auto_begin());
    sticky_disconnect = true;
    for (unsigned i = 0; i < BT_HAL_HOST_CANCEL_POLLS; ++i)
        _bt_hal_host_page_tick(&_host_page_timer, NULL);
    assert(pages == 1 && !_host_sweeping && discoverable_calls == 1);

    reset();
    secondary();
    host_record.selected = 0;
    assert(!_bt_hal_host_auto_begin()); // Manual choice has a separate path.
    assert(pages == 0);
    _bt_hal_reconnect_saved_host();
    assert(bond_adds == 1 && connects == 1 && discoverable_calls == 0);
    floss_addr_t secondary_addr;
    _bt_hal_addr_from_hoja(host_record.hosts[0].host_mac, &secondary_addr);
    assert(memcmp(connected_addr.b, secondary_addr.b, 6) == 0);

    reset();
    secondary();
    host_record.selected = 0;
    memset(gamepad.host_mac_switch, 0xA1, 6);
    memset(switchpair.link_key, 0x77, 16); // Same address, different HHL key.
    _bt_hal_reconnect_saved_host();
    assert(connects == 0 && bond_adds == 0 && discoverable_calls == 1);

    reset();
    secondary();
    host_record.selected = 0;
    _bt_hal_addr_from_hoja(host_record.hosts[0].host_mac, &bond.addr);
    memset(bond.key.key, 0x55, 16); // Stale radio key.
    bond_present = bond_add_fails = true;
    _bt_hal_reconnect_saved_host();
    assert(connects == 0 && bond_adds == 1 && discoverable_calls == 1);

    reset();
    secondary();
    host_record.selected = 0;
    _host_sweeping = true;
    _bt_hal_reconnect_saved_host();
    assert(connects == 0 && bond_adds == 0);

    reset();
    secondary();
    host_record.version = 2;
    assert(!_bt_hal_host_auto_begin()); // Preserve future/invalid records.
    assert(pages == 0);

    reset();
    current_mode = CORE_REPORTFORMAT_SINPUT;
    memset(gamepad.host_mac_sinput, 0x11, 6);
    _bt_hal_reconnect_saved_host();
    assert(connects == 1 && discoverable_calls == 0);

    reset();
    current_mode = CORE_REPORTFORMAT_WII;
    memset(gamepad.host_mac_wii, 0x22, 6);
    _bt_hal_reconnect_saved_host();
    assert(connects == 1 && discoverable_calls == 1);
    puts("production automatic host routing passed");
    return 0;
}
