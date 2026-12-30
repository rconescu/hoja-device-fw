// Host execution of the complete, extracted production GAP and HID connection
// callback bodies. App/Pico side effects are observable shims; FLOSS, its
// virtual flash, and the production console matcher are real source.
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include "test_common.h"
#include "utilities/console_hosts.h"
#include "hal/record_hal.h"

#define HOJA_GCU_R4K_HOST_AUTO 1
#define HOJA_GCU_R4K_HOST_SLOT_GUARD 1
#define HOJA_GCU_R4K_HOST_PROFILE 1
#define HOJA_GCU_R4K_RGB_RULES 1
#define HOJA_GCU_R4K_POWERON_WAKE 1
#define CORE_REPORTFORMAT_SWPRO 1
#define CORE_REPORTFORMAT_SINPUT 2
#define CORE_REPORTFORMAT_WII 3
#define BT_HAL_NO_HANDLE 0xFFFFu
#define NWII_HID_LINK_SUPERVISION_TIMEOUT 3200u
#define TL_HOST 0
#define BOOT_TIMELINE(event, value) ((void)(event), (void)(value))
#define GRIP_TRACE(...) ((void)0)

typedef struct { uint8_t host_mac_switch[6], host_mac_sinput[6], host_mac_wii[6]; } gamepad_config_s;
typedef struct { uint8_t link_key[16]; } switchpair_config_s;
typedef struct { void (*core_connected)(void); } core_params_s;
typedef struct { uint8_t host_mac[6], link_key[16]; } ns_usbpair_s;
static gamepad_config_s gamepad;
static switchpair_config_s switchpair;
static gamepad_config_s *gamepad_config = &gamepad;
static switchpair_config_s *switchpair_config = &switchpair;
static core_params_s params;
static unsigned config_writes, usb_pair_writes, hid_connects;
static unsigned auto_completions;
static bool auto_calling, auto_connected;
static unsigned profile_cancels, manual_profiles, host_profiles;
static uint8_t last_host_profile;
static console_type_t last_rgb_console;
static ns_usbpair_s last_usb_pair;
static bool _host_sweeping, _host_canceling, _host_last_valid;
static bool _pairing_mode, _mode_wii, _wii_page_pending, _wii_fresh_acl;
static bool _connected, _discoverable, _wii_page_answered;
static unsigned _host_page_count, _host_cancel_polls;
static console_host_s _host_pages[CONSOLE_HOSTS_MAX + 1], _host_last;
static floss_timer_t _host_page_timer, _wii_reconnect_timer, _wii_page_stall_timer, _wii_teardown_timer;
static uint16_t _wii_acl_handle = BT_HAL_NO_HANDLE, _wii_teardown_handle = BT_HAL_NO_HANDLE;
static uint32_t _wii_link_lost_deadline_ms, _wii_last_report_ms;
static int current_reportformat = CORE_REPORTFORMAT_SWPRO;
static struct {
    uint32_t magic;
    uint16_t version;
    uint8_t count, selected;
    console_host_s hosts[CONSOLE_HOSTS_MAX];
} host_record;
_Static_assert(sizeof host_record == 120, "host record fixture drifted");

static int core_current_reportformat(void) { return current_reportformat; }
static core_params_s *core_current_params(void) { return &params; }
static bool autodetect_bt_calling(void) { return auto_calling; }
static void _bt_hal_call_done(bool ok)
{ ++auto_completions; auto_connected = ok; auto_calling = false; }
static void _bt_hal_call_link_up(const floss_gap_evt_t *evt) { (void)evt; }
static void _bt_hal_on_ready(void) {}
static void _bt_hal_beacon_stop(void) {}
static bool _bt_hal_is_wii(void) { return false; }
static void _bt_hal_shutdown(void) {}
static void _bt_hal_switch_acl_down(bool gameplay_acl) { (void)gameplay_acl; }
static void _bt_hal_apply_scan(void) {}
static void _bt_hal_swift_pair_stop(void) {}
static void _bt_hal_report_timer_start(void) {}
static void _bt_hal_clock_start(void) {}
static uint32_t _bt_hal_now_ms(void) { return 0; }
static void settings_commit_blocks(void) { ++config_writes; }
static void profiles_cancel_host_profile(void) { ++profile_cancels; }
static void profiles_queue_manual_profile(void) { ++manual_profiles; }
static void profiles_queue_host_profile(uint8_t profile)
{ ++host_profiles; last_host_profile = profile; }
static void rgb_rules_set_console_type(console_type_t type)
{ last_rgb_console = type; }
static void ns_api_hook_set_usbpair(ns_usbpair_s pair) { last_usb_pair = pair; ++usb_pair_writes; }
static void _bt_hal_addr_to_hoja(const floss_addr_t *addr, uint8_t *mac)
{ for (unsigned i = 0; i < 6; ++i) mac[i] = addr->b[5u - i]; }
static void _bt_hal_reverse_bytes(const uint8_t *in, uint8_t *out, size_t n)
{ for (size_t i = 0; i < n; ++i) out[i] = in[n - 1u - i]; }

// The callback definitions below are copied mechanically from the pinned
// production HAL source at test time. There is no hand-written callback model.
#include "generated-floss-hal-callbacks.inc"

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    if (len) *len = 0;
    if (id != RECORD_HAL_ID_CONSOLE_HOSTS || host_record.magic != 0x54534F48u)
        return NULL;
    if (len) *len = sizeof host_record;
    return (const uint8_t *)&host_record;
}
bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{ (void)id; (void)parts; (void)count; return false; }

static void on_connected(const floss_addr_t *host)
{ ++hid_connects; _bt_hal_on_connected(host); }
static const floss_hid_callbacks_t callbacks = {.on_connected = on_connected};
static floss_hid_config_t config;
static bool ready(void *unused) { (void)unused; return floss_hci_ready(); }
static void reset_app(void)
{
    memset(&gamepad, 0, sizeof gamepad);
    memset(&switchpair, 0, sizeof switchpair);
    memset(&host_record, 0, sizeof host_record);
    memset(&_host_last, 0, sizeof _host_last);
    _host_last_valid = false;
    _host_sweeping = _host_canceling = false;
    _host_page_count = _host_cancel_polls = 0;
    _pairing_mode = _mode_wii = _connected = _discoverable = false;
    _wii_acl_handle = _wii_teardown_handle = BT_HAL_NO_HANDLE;
    config_writes = usb_pair_writes = hid_connects = 0;
    auto_completions = 0;
    auto_calling = auto_connected = false;
    profile_cancels = manual_profiles = host_profiles = 0;
    last_host_profile = 0xFF;
    last_rgb_console = CONSOLE_TYPE_UNKNOWN;
    memset(&last_usb_pair, 0, sizeof last_usb_pair);
    current_reportformat = CORE_REPORTFORMAT_SWPRO;
}
static void start(void)
{
    reset_app();
    floss_tc_hid_config(&config, 0);
    config.auto_reconnect = false;
    floss_init_t init = {.transport = floss_tc_sim_init(NULL), .chipset = NULL};
    ASSERT_EQ(floss_init(&init), FLOSS_OK);
    ASSERT_EQ(floss_gap_add_listener(_bt_hal_gap_event, NULL), FLOSS_OK);
    ASSERT_EQ(floss_hid_init(&config, &callbacks), FLOSS_OK);
    ASSERT_EQ(floss_start(), FLOSS_OK);
    ASSERT_TRUE(floss_sim_pump_until(ready, NULL, 5000));
    floss_sim_pump(20);
}

TEST(undurable_pair_cannot_replace_manufacturer_pair)
{
    start();
    memset(gamepad.host_mac_switch, 0x42, 6);
    memset(switchpair.link_key, 0x77, 16);
    uint8_t original[6];
    memcpy(original, gamepad.host_mac_switch, 6);
    _pairing_mode = true;
    uint16_t h = floss_tc_host_connect();
    floss_test_store_fail_next_write(FLOSS_STORE_KEY_BOND_BASE);
    floss_tc_host_pair(h);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(h, &control, &interrupt);
    ASSERT_EQ(hid_connects, 1);
    ASSERT_EQ(usb_pair_writes, 0);
    ASSERT_EQ(config_writes, 0);
    ASSERT_MEM_EQ(gamepad.host_mac_switch, original, 6);
    ASSERT_FALSE(_host_last_valid);
    ASSERT_EQ(profile_cancels, 1);
    ASSERT_EQ(manual_profiles, 1);
    ASSERT_EQ(host_profiles, 0);
    ASSERT_EQ(last_rgb_console, CONSOLE_TYPE_UNKNOWN);
    floss_tc_assert_sim_clean();
}

TEST(durable_pair_then_restart_selects_exact_peer)
{
    start();
    uint16_t h = floss_tc_host_connect();
    floss_tc_host_pair(h);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(h, &control, &interrupt);
    ASSERT_EQ(hid_connects, 1);
    ASSERT_EQ(usb_pair_writes, 1);
    ASSERT_EQ(config_writes, 1);
    ASSERT_FALSE(_host_last_valid); // HHL's key is applied after this callback.
    uint8_t saved_mac[6], saved_key[16];
    memcpy(saved_mac, gamepad.host_mac_switch, 6);
    memcpy(saved_key, last_usb_pair.link_key, 16);
    memcpy(switchpair.link_key, saved_key, 16);
    start(); // FLOSS reloads the same virtual flash after an application restart.
    memcpy(gamepad.host_mac_switch, saved_mac, 6);
    memcpy(switchpair.link_key, saved_key, 16);
    ASSERT_NOT_NULL(floss_gap_bond_find(&floss_tc_host));
    _host_sweeping = true;
    memset(_host_pages[0].host_mac, 0x99, 6); // Outbound page targets another host.
    (void)floss_tc_hid_session(&control, &interrupt);
    ASSERT_EQ(hid_connects, 1);
    ASSERT_TRUE(_host_last_valid);
    ASSERT_FALSE(_host_sweeping);
    ASSERT_EQ(_host_page_count, 0);
    ASSERT_EQ(config_writes, 0);
    ASSERT_MEM_EQ(_host_last.host_mac, saved_mac, 6);
    ASSERT_MEM_EQ(_host_last.link_key, saved_key, 16);
    floss_tc_assert_sim_clean();
}

TEST(undurable_pair_cannot_replace_sinput_or_wii_host)
{
    for (int mode = CORE_REPORTFORMAT_SINPUT; mode <= CORE_REPORTFORMAT_WII; ++mode) {
        start();
        current_reportformat = mode;
        uint8_t *saved = mode == CORE_REPORTFORMAT_SINPUT ?
            gamepad.host_mac_sinput : gamepad.host_mac_wii;
        memset(saved, 0x42, 6);
        _pairing_mode = true;
        uint16_t h = floss_tc_host_connect();
        floss_test_store_fail_next_write(FLOSS_STORE_KEY_BOND_BASE);
        floss_tc_host_pair(h);
        floss_sim_chan_t *control, *interrupt;
        floss_tc_hid_open(h, &control, &interrupt);
        const uint8_t expected[6] = {0x42, 0x42, 0x42, 0x42, 0x42, 0x42};
        ASSERT_EQ(hid_connects, 1);
        ASSERT_EQ(config_writes, 0);
        ASSERT_MEM_EQ(saved, expected, 6);
        floss_tc_assert_sim_clean();
    }
}

TEST(changed_legacy_key_cannot_select_connected_host)
{
    start();
    uint16_t h = floss_tc_host_connect();
    floss_tc_host_pair(h);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(h, &control, &interrupt);
    uint8_t saved_mac[6], saved_key[16];
    memcpy(saved_mac, gamepad.host_mac_switch, 6);
    memcpy(saved_key, last_usb_pair.link_key, 16);
    start();
    memcpy(gamepad.host_mac_switch, saved_mac, 6);
    memcpy(switchpair.link_key, saved_key, 16);
    ASSERT_NOT_NULL(floss_gap_bond_find(&floss_tc_host));
    host_record.magic = 0x54534F48u;
    host_record.version = 1;
    host_record.count = 1;
    host_record.selected = CONSOLE_HOSTS_AUTO;
    memcpy(host_record.hosts[0].host_mac, saved_mac, 6);
    memcpy(host_record.hosts[0].link_key, saved_key, 16);
    host_record.hosts[0].console_type = CONSOLE_TYPE_SWITCH_2;
    host_record.hosts[0].confirmation = CONSOLE_CONFIRM_OWNER;
    host_record.hosts[0].profile = 2;
    switchpair.link_key[0] ^= 0x5Au;
    (void)floss_tc_hid_session(&control, &interrupt);
    ASSERT_EQ(hid_connects, 1);
    ASSERT_FALSE(_host_last_valid);
    ASSERT_EQ(config_writes, 0);
    ASSERT_EQ(host_profiles, 0);
    ASSERT_EQ(last_rgb_console, CONSOLE_TYPE_UNKNOWN);
    floss_tc_assert_sim_clean();
}

TEST(confirmed_switch2_bond_sets_profile_and_rgb_context)
{
    start();
    uint16_t h = floss_tc_host_connect();
    floss_tc_host_pair(h);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(h, &control, &interrupt);
    uint8_t saved_mac[6], saved_key[16];
    memcpy(saved_mac, gamepad.host_mac_switch, 6);
    memcpy(saved_key, last_usb_pair.link_key, 16);
    start();
    memcpy(gamepad.host_mac_switch, saved_mac, 6);
    memcpy(switchpair.link_key, saved_key, 16);
    host_record.magic = 0x54534F48u;
    host_record.version = 1;
    host_record.count = 1;
    host_record.selected = CONSOLE_HOSTS_AUTO;
    memcpy(host_record.hosts[0].host_mac, saved_mac, 6);
    memcpy(host_record.hosts[0].link_key, saved_key, 16);
    host_record.hosts[0].console_type = CONSOLE_TYPE_SWITCH_2;
    host_record.hosts[0].confirmation = CONSOLE_CONFIRM_OWNER;
    host_record.hosts[0].profile = 2;
    (void)floss_tc_hid_session(&control, &interrupt);
    ASSERT_EQ(hid_connects, 1);
    ASSERT_TRUE(_host_last_valid);
    ASSERT_EQ(host_profiles, 1);
    ASSERT_EQ(last_host_profile, 2);
    ASSERT_EQ(last_rgb_console, CONSOLE_TYPE_SWITCH_2);
    ASSERT_EQ(config_writes, 0);
    floss_tc_assert_sim_clean();
}

TEST(inbound_secondary_does_not_inherit_outbound_identity_or_overwrite_hhl)
{
    start();
    uint16_t h = floss_tc_host_connect();
    floss_tc_host_pair(h);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(h, &control, &interrupt);
    uint8_t secondary_mac[6], secondary_key[16];
    memcpy(secondary_mac, gamepad.host_mac_switch, 6);
    memcpy(secondary_key, last_usb_pair.link_key, 16);
    start();
    memset(gamepad.host_mac_switch, 0x42, 6);
    memset(switchpair.link_key, 0x77, 16);
    host_record.magic = 0x54534F48u;
    host_record.version = 1;
    host_record.count = 1;
    host_record.selected = CONSOLE_HOSTS_AUTO;
    memcpy(host_record.hosts[0].host_mac, secondary_mac, 6);
    memcpy(host_record.hosts[0].link_key, secondary_key, 16);
    host_record.hosts[0].console_type = CONSOLE_TYPE_SWITCH_1;
    host_record.hosts[0].confirmation = CONSOLE_CONFIRM_OWNER;
    host_record.hosts[0].profile = 2;
    _host_sweeping = true;
    memset(_host_pages[0].host_mac, 0x42, 6);
    (void)floss_tc_hid_session(&control, &interrupt);
    ASSERT_EQ(hid_connects, 1);
    ASSERT_TRUE(_host_last_valid);
    ASSERT_MEM_EQ(_host_last.host_mac, secondary_mac, 6);
    ASSERT_MEM_EQ(_host_last.link_key, secondary_key, 16);
    const uint8_t legacy_mac[6] = {0x42, 0x42, 0x42, 0x42, 0x42, 0x42};
    ASSERT_MEM_EQ(gamepad.host_mac_switch, legacy_mac, 6);
    ASSERT_EQ(config_writes, 0);
    ASSERT_EQ(usb_pair_writes, 0);
    ASSERT_EQ(profile_cancels, 1);
    ASSERT_EQ(manual_profiles, 1);
    ASSERT_EQ(host_profiles, 1);
    ASSERT_EQ(last_host_profile, 2);
    ASSERT_EQ(last_rgb_console, CONSOLE_TYPE_SWITCH_1);
    floss_tc_assert_sim_clean();
}

TEST(auto_switch_call_completes_once_on_hid_connection)
{
    start();
    auto_calling = true;
    _host_sweeping = true;
    _host_page_count = 2;
    uint16_t handle = floss_tc_host_connect();
    floss_tc_host_pair(handle);
    floss_sim_chan_t *control, *interrupt;
    floss_tc_hid_open(handle, &control, &interrupt);
    ASSERT_EQ(hid_connects, 1);
    ASSERT_EQ(auto_completions, 1);
    ASSERT_TRUE(auto_connected);
    ASSERT_FALSE(auto_calling);
    ASSERT_FALSE(_host_sweeping);
    ASSERT_EQ(_host_page_count, 0);
    floss_tc_assert_sim_clean();
}

static const floss_test_case_t tests[] = {
    TEST_CASE(undurable_pair_cannot_replace_manufacturer_pair),
    TEST_CASE(durable_pair_then_restart_selects_exact_peer),
    TEST_CASE(undurable_pair_cannot_replace_sinput_or_wii_host),
    TEST_CASE(changed_legacy_key_cannot_select_connected_host),
    TEST_CASE(confirmed_switch2_bond_sets_profile_and_rgb_context),
    TEST_CASE(inbound_secondary_does_not_inherit_outbound_identity_or_overwrite_hhl),
    TEST_CASE(auto_switch_call_completes_once_on_hid_connection),
};
FLOSS_TEST_MAIN("gcu_hal_callback", tests)
