// Production HHL forget callback and ID 5 store, with virtual durable flash.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "floss/floss.h"
#include "hal/record_hal.h"
#include "utilities/console_hosts.h"

#define HOJA_GCU_R4K_HOST_FORGET_SYNC 1
#define CORE_REPORTFORMAT_SWPRO 1
#define CORE_REPORTFORMAT_WII 2
#define CORE_REPORTFORMAT_SINPUT 3
typedef int core_reportformat_t;
typedef struct {
    uint8_t host_mac_switch[6], host_mac_wii[6], host_mac_sinput[6];
} gamepad_config_s;
typedef struct { uint8_t link_key[16]; } switchpair_config_s;
static gamepad_config_s gamepad;
static switchpair_config_s switchpair;
static gamepad_config_s *gamepad_config = &gamepad;
static switchpair_config_s *switchpair_config = &switchpair;
static uint8_t durable_record[120];
static bool record_present, fail_record_write, bond_present;
static floss_err_t bond_forget_result;
static unsigned record_writes, bond_forgets, settings_commits;
static char events[8];
static unsigned event_count;
static const uint8_t legacy_mac[6] = {1, 2, 3, 4, 5, 6};
static const uint8_t legacy_key[16] = {1, 2, 3, 4, 5, 6, 7, 8,
                                       9, 10, 11, 12, 13, 14, 15, 16};

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    assert(id == RECORD_HAL_ID_CONSOLE_HOSTS);
    if (len) *len = record_present ? sizeof durable_record : 0;
    return record_present ? durable_record : NULL;
}
bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    assert(id == RECORD_HAL_ID_CONSOLE_HOSTS && count == 1);
    assert(parts[0].len == sizeof durable_record);
    ++record_writes;
    if (fail_record_write) return false;
    memcpy(durable_record, parts[0].data, sizeof durable_record);
    record_present = true;
    events[event_count++] = 'D';
    return true;
}
static bool _bt_hal_is_stored_identity_valid(const uint8_t *bytes)
{ return bytes && bytes[0] != 0 && bytes[0] != 0xFF; }
static void _bt_hal_addr_from_hoja(const uint8_t *mac, floss_addr_t *addr)
{ for (unsigned i = 0; i < 6; ++i) addr->b[i] = mac[5 - i]; }
floss_err_t floss_gap_bond_forget(const floss_addr_t *addr)
{
    assert(addr->b[0] == legacy_mac[5]);
    ++bond_forgets;
    if (bond_forget_result == FLOSS_OK) bond_present = false;
    events[event_count++] = 'B';
    return bond_forget_result;
}
void settings_commit_blocks(void)
{ ++settings_commits; events[event_count++] = 'S'; }

#include "production-forget.inc"

static void reset_fixture(bool stored_host)
{
    memset(&gamepad, 0, sizeof gamepad);
    memset(&switchpair, 0, sizeof switchpair);
    memset(durable_record, 0, sizeof durable_record);
    memcpy(gamepad.host_mac_switch, legacy_mac, sizeof legacy_mac);
    memcpy(switchpair.link_key, legacy_key, sizeof legacy_key);
    record_present = false;
    fail_record_write = false;
    bond_present = true;
    bond_forget_result = FLOSS_OK;
    record_writes = bond_forgets = settings_commits = event_count = 0;
    memset(events, 0, sizeof events);
    if (stored_host) {
        assert(console_hosts_remember_classic(legacy_mac, legacy_key, 0));
        assert(record_present);
    }
    record_writes = event_count = 0;
    memset(events, 0, sizeof events);
}

int main(void)
{
    console_hosts_s hosts;

    reset_fixture(true);
    fail_record_write = true;
    assert(!transport_bt_forget_host(CORE_REPORTFORMAT_SWPRO));
    assert(record_writes == 1 && bond_forgets == 0 && settings_commits == 0);
    assert(bond_present && memcmp(gamepad.host_mac_switch, legacy_mac, 6) == 0);
    assert(memcmp(switchpair.link_key, legacy_key, 16) == 0);
    assert(console_hosts_load(&hosts) && hosts.count == 1);

    fail_record_write = false;
    assert(transport_bt_forget_host(CORE_REPORTFORMAT_SWPRO));
    assert(strcmp(events, "DBS") == 0);
    assert(record_writes == 2 && bond_forgets == 1 && settings_commits == 1);
    assert(console_hosts_load(&hosts) && hosts.count == 0);

    reset_fixture(true);
    bond_forget_result = FLOSS_ERR_IO;
    assert(!transport_bt_forget_host(CORE_REPORTFORMAT_SWPRO));
    assert(strcmp(events, "DB") == 0);
    assert(bond_present && settings_commits == 0);
    assert(memcmp(gamepad.host_mac_switch, legacy_mac, 6) == 0);
    assert(memcmp(switchpair.link_key, legacy_key, 16) == 0);
    assert(console_hosts_load(&hosts) && hosts.count == 0);
    bond_forget_result = FLOSS_OK;
    assert(transport_bt_forget_host(CORE_REPORTFORMAT_SWPRO));
    assert(strcmp(events, "DBBS") == 0);
    assert(gamepad.host_mac_switch[0] == 0 && switchpair.link_key[0] == 0);
    // Power loss before deferred HHL commit can leave its old durable slot,
    // but it cannot resurrect the removed ID 5 host or authorize its wake.
    memcpy(gamepad.host_mac_switch, legacy_mac, 6);
    memcpy(switchpair.link_key, legacy_key, 16);
    assert(console_hosts_load(&hosts) && hosts.count == 0);

    reset_fixture(false);
    bond_forget_result = FLOSS_ERR_NOT_FOUND;
    assert(transport_bt_forget_host(CORE_REPORTFORMAT_SWPRO));
    assert(strcmp(events, "BS") == 0 && record_writes == 0);

    reset_fixture(true);
    durable_record[0] ^= 1; // Invalid/future ID 5 cannot be used by this app.
    assert(transport_bt_forget_host(CORE_REPORTFORMAT_SWPRO));
    assert(strcmp(events, "BS") == 0 && record_writes == 0);
    assert(!console_hosts_load(&hosts));

    reset_fixture(true);
    assert(!transport_bt_forget_host(99));
    assert(event_count == 0 && bond_present && record_writes == 0);
    puts("production host-forget callback ordering: 6 cases passed");
    return 0;
}
