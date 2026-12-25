#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "hal/record_hal.h"
#include "utilities/console_hosts.h"

static uint8_t stored[RECORD_HAL_PAYLOAD_MAX_LEN];
static uint32_t stored_len;
static unsigned writes;
static bool fail_write;

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    assert(id == RECORD_HAL_ID_CONSOLE_HOSTS);
    if (len)
        *len = stored_len;
    return stored_len ? stored : NULL;
}

bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    assert(id == RECORD_HAL_ID_CONSOLE_HOSTS && count == 1 && parts[0].len <= sizeof(stored));
    ++writes;
    if (fail_write)
        return false;
    memcpy(stored, parts[0].data, parts[0].len);
    stored_len = parts[0].len;
    return true;
}

static console_host_s host(uint8_t address, uint8_t key, console_type_t type,
                           console_wake_t wake, uint8_t profile, uint8_t priority)
{
    console_host_s result = {.console_type = type, .wake = wake,
                             .profile = profile, .priority = priority,
                             .confirmation = type == CONSOLE_TYPE_UNKNOWN ? CONSOLE_CONFIRM_NONE :
                                             (type == CONSOLE_TYPE_SWITCH_2 ? CONSOLE_CONFIRM_USB :
                                                                              CONSOLE_CONFIRM_OWNER)};
    memset(result.host_mac, address, sizeof(result.host_mac));
    memset(result.link_key, key, sizeof(result.link_key));
    return result;
}

int main(void)
{
    uint8_t reply[CONSOLE_HOSTS_CONFIG_REPLY_LEN];
    assert(!console_hosts_config_reply(0, NULL));
    assert(console_hosts_config_reply(0, reply) && reply[2] == 1);
    for (unsigned i = 3; i < sizeof(reply); ++i)
        assert(reply[i] == 0);

    console_hosts_s unchanged = {.count = 9};
    assert(!console_hosts_load(&unchanged) && unchanged.count == 9);

    console_hosts_s db = {.count = 2, .selected = CONSOLE_HOSTS_AUTO};
    db.hosts[0] = host(2, 3, CONSOLE_TYPE_SWITCH_2, CONSOLE_WAKE_SWITCH_2, 1, 2);
    db.hosts[1] = host(4, 5, CONSOLE_TYPE_SWITCH_1, CONSOLE_WAKE_NONE, 3, 0);
    assert(console_hosts_save(&db) && writes == 1);
    assert(console_hosts_save(&db) && writes == 1); // No flash wear for an unchanged record.
    console_hosts_s loaded = {0};
    assert(console_hosts_load(&loaded));
    assert(memcmp(&db, &loaded, sizeof(db)) == 0);
    assert(console_hosts_config_reply(CONSOLE_HOSTS_CONFIG_HEADER_ONLY, reply));
    assert(reply[0] == CONSOLE_HOSTS_CONFIG_ID &&
           reply[1] == CONSOLE_HOSTS_CONFIG_VERSION && reply[2] == 0 &&
           reply[3] == 2 && reply[4] == CONSOLE_HOSTS_AUTO &&
           reply[5] == CONSOLE_HOSTS_CONFIG_HEADER_ONLY);
    for (unsigned i = 6; i < sizeof(reply); ++i)
        assert(reply[i] == 0);
    assert(console_hosts_config_reply(0, reply) && reply[2] == 0);
    assert(memcmp(&reply[6], db.hosts[0].host_mac, 6) == 0);
    assert(reply[12] == CONSOLE_TYPE_SWITCH_2 && reply[13] == CONSOLE_WAKE_SWITCH_2 &&
           reply[14] == 1 && reply[15] == 2 && reply[16] == CONSOLE_CONFIRM_USB);
    for (unsigned i = 0; i + sizeof(db.hosts[0].link_key) <= sizeof(reply); ++i)
        assert(memcmp(reply + i, db.hosts[0].link_key, sizeof(db.hosts[0].link_key)) != 0);
    assert(console_hosts_config_reply(2, reply) && reply[2] == 2 && reply[3] == 2);
    for (unsigned i = 6; i < sizeof(reply); ++i)
        assert(reply[i] == 0);

    console_host_s attempts[CONSOLE_HOSTS_ATTEMPTS_MAX];
    assert(console_hosts_plan_attempts(&db, db.hosts[0].host_mac, db.hosts[0].link_key,
                                       attempts) == 2);
    assert(memcmp(attempts[0].host_mac, db.hosts[0].host_mac, 6) == 0 &&
           attempts[0].console_type == CONSOLE_TYPE_SWITCH_2 &&
           memcmp(attempts[1].host_mac, db.hosts[1].host_mac, 6) == 0);
    console_hosts_s prioritized = db;
    prioritized.count = 3;
    prioritized.hosts[1].priority = 3;
    prioritized.hosts[2] = host(6, 7, CONSOLE_TYPE_SWITCH_1, CONSOLE_WAKE_NONE, 2, 0);
    assert(console_hosts_plan_attempts(&prioritized, db.hosts[0].host_mac,
                                       db.hosts[0].link_key, attempts) == 3);
    assert(memcmp(attempts[0].host_mac, db.hosts[0].host_mac, 6) == 0);
    assert(memcmp(attempts[1].host_mac, prioritized.hosts[2].host_mac, 6) == 0);
    assert(memcmp(attempts[2].host_mac, prioritized.hosts[1].host_mac, 6) == 0);
    uint8_t changed_key[16];
    memset(changed_key, 7, sizeof(changed_key));
    assert(console_hosts_plan_attempts(&db, db.hosts[0].host_mac, changed_key, attempts) == 2);
    assert(attempts[0].console_type == CONSOLE_TYPE_UNKNOWN &&
           attempts[0].wake == CONSOLE_WAKE_NONE &&
           memcmp(attempts[0].link_key, changed_key, 16) == 0);
    assert(console_hosts_plan_attempts(NULL, db.hosts[0].host_mac, db.hosts[0].link_key,
                                       attempts) == 1 && attempts[0].wake == CONSOLE_WAKE_NONE);
    assert(console_hosts_plan_attempts(&db, NULL, NULL, attempts) == 2 &&
           attempts[0].console_type == CONSOLE_TYPE_SWITCH_1);
    console_host_s connected = {0};
    assert(console_hosts_match_connected(&db, db.hosts[0].host_mac, db.hosts[0].link_key,
                                         db.hosts[1].host_mac, db.hosts[1].link_key, &connected));
    assert(memcmp(&connected, &db.hosts[1], sizeof(connected)) == 0);
    assert(console_hosts_match_connected(&db, db.hosts[0].host_mac, db.hosts[0].link_key,
                                         db.hosts[0].host_mac, db.hosts[0].link_key, &connected));
    assert(memcmp(&connected, &db.hosts[0], sizeof(connected)) == 0);
    assert(!console_hosts_match_connected(&db, db.hosts[0].host_mac, db.hosts[0].link_key,
                                          db.hosts[1].host_mac, changed_key, &connected));
    assert(memcmp(&connected, &(console_host_s){0}, sizeof(connected)) == 0);
    uint8_t unknown_mac[6];
    memset(unknown_mac, 8, sizeof(unknown_mac));
    assert(!console_hosts_match_connected(&db, db.hosts[0].host_mac, db.hosts[0].link_key,
                                          unknown_mac, db.hosts[0].link_key, &connected));
    assert(memcmp(&connected, &(console_host_s){0}, sizeof(connected)) == 0);
    assert(!console_hosts_match_connected(&db, db.hosts[0].host_mac, changed_key,
                                          db.hosts[0].host_mac, db.hosts[0].link_key, &connected));
    assert(!console_hosts_match_connected(&db, db.hosts[0].host_mac, db.hosts[0].link_key,
                                          db.hosts[1].host_mac, db.hosts[1].link_key, NULL));
    assert(console_hosts_match_connected(NULL, db.hosts[0].host_mac, db.hosts[0].link_key,
                                         db.hosts[0].host_mac, db.hosts[0].link_key, &connected));
    assert(console_hosts_legacy_pair_write_allowed(&db, db.hosts[0].host_mac,
                                                    db.hosts[0].host_mac, false));
    assert(!console_hosts_legacy_pair_write_allowed(&db, db.hosts[0].host_mac,
                                                     db.hosts[1].host_mac, false));
    assert(!console_hosts_legacy_pair_write_allowed(&db, db.hosts[0].host_mac,
                                                     unknown_mac, false));
    assert(console_hosts_legacy_pair_write_allowed(&db, db.hosts[0].host_mac,
                                                    unknown_mac, true));
    assert(console_hosts_legacy_pair_write_allowed(NULL, db.hosts[0].host_mac,
                                                    unknown_mac, false));
    console_hosts_s invalid_db = db;
    invalid_db.count = CONSOLE_HOSTS_MAX + 1;
    assert(console_hosts_legacy_pair_write_allowed(&invalid_db, db.hosts[0].host_mac,
                                                    unknown_mac, false));
    uint8_t blank_mac[6] = {0};
    assert(console_hosts_legacy_pair_write_allowed(&db, blank_mac,
                                                    unknown_mac, false));
    assert(!console_hosts_legacy_pair_write_allowed(&db, db.hosts[0].host_mac,
                                                     blank_mac, true));
    console_hosts_s manual = db;
    manual.selected = 1;
    assert(console_hosts_plan_attempts(&manual, db.hosts[0].host_mac, db.hosts[0].link_key,
                                       attempts) == 1 &&
           memcmp(attempts[0].host_mac, db.hosts[1].host_mac, 6) == 0);
    assert(!console_hosts_match_connected(&manual, db.hosts[0].host_mac,
                                          db.hosts[0].link_key, db.hosts[0].host_mac,
                                          db.hosts[0].link_key, &connected));
    assert(console_hosts_match_connected(&manual, db.hosts[0].host_mac,
                                         db.hosts[0].link_key, db.hosts[1].host_mac,
                                         db.hosts[1].link_key, &connected));
    manual.selected = 0;
    assert(console_hosts_plan_attempts(&manual, db.hosts[0].host_mac, changed_key,
                                       attempts) == 0);
    uint8_t blank_key[16] = {0};
    assert(console_hosts_plan_attempts(&db, db.hosts[0].host_mac, blank_key,
                                       attempts) == 1 &&
           memcmp(attempts[0].host_mac, db.hosts[1].host_mac, 6) == 0);
    assert(console_hosts_plan_attempts(&db, NULL, NULL, NULL) == 0);

    // The one native wake record belongs to the legacy pair. A secondary
    // gameplay link or manual selection must not wake a different console.
    assert(console_hosts_legacy_wake_allowed(NULL, db.hosts[0].host_mac,
                                              db.hosts[0].link_key, NULL, NULL));
    assert(console_hosts_legacy_wake_allowed(&db, db.hosts[0].host_mac,
                                              db.hosts[0].link_key, NULL, NULL));
    console_hosts_s automatic = db;
    automatic.hosts[0].wake = CONSOLE_WAKE_NONE;
    assert(!console_hosts_legacy_wake_allowed(&automatic, db.hosts[0].host_mac,
                                               db.hosts[0].link_key, NULL, NULL));
    automatic.hosts[0].console_type = CONSOLE_TYPE_SWITCH_1;
    automatic.hosts[0].wake = CONSOLE_WAKE_SWITCH_1;
    assert(!console_hosts_legacy_wake_allowed(&automatic, db.hosts[0].host_mac,
                                               db.hosts[0].link_key, NULL, NULL));
    automatic.hosts[0].console_type = CONSOLE_TYPE_UNKNOWN;
    automatic.hosts[0].wake = CONSOLE_WAKE_NONE;
    automatic.hosts[0].confirmation = CONSOLE_CONFIRM_NONE;
    assert(console_hosts_legacy_wake_allowed(&automatic, db.hosts[0].host_mac,
                                              db.hosts[0].link_key, NULL, NULL));
    assert(console_hosts_legacy_wake_allowed(&db, db.hosts[0].host_mac,
                                              db.hosts[0].link_key, db.hosts[0].host_mac,
                                              db.hosts[0].link_key));
    assert(!console_hosts_legacy_wake_allowed(&db, db.hosts[0].host_mac,
                                               db.hosts[0].link_key, db.hosts[1].host_mac,
                                               db.hosts[1].link_key));
    assert(!console_hosts_legacy_wake_allowed(&db, db.hosts[0].host_mac,
                                               db.hosts[0].link_key, db.hosts[0].host_mac,
                                               changed_key));
    assert(!console_hosts_legacy_wake_allowed(&db, db.hosts[0].host_mac,
                                               db.hosts[0].link_key, db.hosts[0].host_mac,
                                               NULL));
    manual = db;
    manual.selected = 1;
    assert(!console_hosts_legacy_wake_allowed(&manual, db.hosts[0].host_mac,
                                               db.hosts[0].link_key, NULL, NULL));
    manual.selected = 0;
    assert(console_hosts_legacy_wake_allowed(&manual, db.hosts[0].host_mac,
                                              db.hosts[0].link_key, NULL, NULL));
    manual.hosts[0].wake = CONSOLE_WAKE_NONE;
    assert(!console_hosts_legacy_wake_allowed(&manual, db.hosts[0].host_mac,
                                               db.hosts[0].link_key, NULL, NULL));
    manual.hosts[0].wake = CONSOLE_WAKE_SWITCH_2;
    assert(!console_hosts_legacy_wake_allowed(&manual, db.hosts[0].host_mac,
                                               changed_key, NULL, NULL));
    assert(!console_hosts_legacy_wake_allowed(&db, db.hosts[0].host_mac,
                                               blank_key, NULL, NULL));

    // An exact secondary bond must not rewrite HHL's legacy pair on connect.
    assert(console_hosts_is_secondary_bond(&db, db.hosts[0].host_mac,
                                           db.hosts[1].host_mac, db.hosts[1].link_key));
    assert(!console_hosts_is_secondary_bond(&db, db.hosts[0].host_mac,
                                            db.hosts[0].host_mac, db.hosts[0].link_key));
    assert(!console_hosts_is_secondary_bond(&db, db.hosts[0].host_mac,
                                            db.hosts[1].host_mac, changed_key));
    assert(!console_hosts_is_secondary_bond(&db, db.hosts[0].host_mac,
                                            db.hosts[1].host_mac, NULL));
    console_hosts_s damaged = db;
    memset(damaged.hosts[1].link_key, 0, sizeof(damaged.hosts[1].link_key));
    assert(!console_hosts_is_secondary_bond(&damaged, db.hosts[0].host_mac,
                                            db.hosts[1].host_mac, db.hosts[1].link_key));
    assert(console_hosts_confirmed_type_for_bond(&db, db.hosts[0].host_mac,
                                                  db.hosts[0].link_key, db.hosts[0].host_mac,
                                                  db.hosts[0].link_key) == CONSOLE_TYPE_SWITCH_2);
    assert(console_hosts_confirmed_type_for_bond(&db, db.hosts[0].host_mac,
                                                  db.hosts[0].link_key, db.hosts[1].host_mac,
                                                  db.hosts[1].link_key) == CONSOLE_TYPE_SWITCH_1);
    uint8_t associated_profile = 99;
    assert(console_hosts_confirmed_profile_for_bond(&db, db.hosts[0].host_mac,
                                                     db.hosts[0].link_key, db.hosts[1].host_mac,
                                                     db.hosts[1].link_key, &associated_profile));
    assert(associated_profile == 3);
    associated_profile = 99;
    assert(!console_hosts_confirmed_profile_for_bond(&db, db.hosts[0].host_mac,
                                                      changed_key, db.hosts[0].host_mac,
                                                      db.hosts[0].link_key, &associated_profile));
    assert(associated_profile == 99);
    assert(console_hosts_confirmed_type_for_bond(&db, db.hosts[0].host_mac,
                                                  changed_key, db.hosts[0].host_mac,
                                                  db.hosts[0].link_key) == CONSOLE_TYPE_UNKNOWN);
    assert(console_hosts_confirmed_type_for_bond(&db, db.hosts[0].host_mac,
                                                  db.hosts[0].link_key, db.hosts[1].host_mac,
                                                  changed_key) == CONSOLE_TYPE_UNKNOWN);
    assert(console_hosts_confirmed_type_for_bond(&damaged, db.hosts[0].host_mac,
                                                  db.hosts[0].link_key, db.hosts[1].host_mac,
                                                  db.hosts[1].link_key) == CONSOLE_TYPE_UNKNOWN);
    console_hosts_s unconfirmed = db;
    unconfirmed.hosts[1].console_type = CONSOLE_TYPE_UNKNOWN;
    unconfirmed.hosts[1].confirmation = CONSOLE_CONFIRM_NONE;
    assert(console_hosts_confirmed_type_for_bond(&unconfirmed, db.hosts[0].host_mac,
                                                  db.hosts[0].link_key, db.hosts[1].host_mac,
                                                  db.hosts[1].link_key) == CONSOLE_TYPE_UNKNOWN);
    assert(!console_hosts_confirmed_profile_for_bond(&unconfirmed, db.hosts[0].host_mac,
                                                      db.hosts[0].link_key, db.hosts[1].host_mac,
                                                      db.hosts[1].link_key, &associated_profile));
    assert(associated_profile == 99);

    const bool both[CONSOLE_HOSTS_MAX] = {true, true};
    const bool first_only[CONSOLE_HOSTS_MAX] = {true};
    assert(console_hosts_pick(&loaded, both) == 1);
    assert(console_hosts_pick(&loaded, first_only) == 0);
    loaded.selected = 0;
    assert(console_hosts_pick(&loaded, both) == 0);
    loaded.selected = 1;
    assert(console_hosts_pick(&loaded, first_only) == -1); // Manual choice has no fallback.

    loaded.selected = CONSOLE_HOSTS_AUTO;
    memset(loaded.hosts[1].host_mac, 2, sizeof(loaded.hosts[1].host_mac));
    assert(!console_hosts_save(&loaded)); // Duplicate address.
    loaded = db;
    loaded.hosts[0].console_type = CONSOLE_TYPE_UNKNOWN;
    assert(!console_hosts_save(&loaded)); // Unknown hosts cannot claim native wake.
    loaded = db;
    loaded.hosts[0].confirmation = CONSOLE_CONFIRM_NONE;
    assert(!console_hosts_save(&loaded)); // A console type needs evidence.
    loaded = db;
    loaded.hosts[0].profile = 4;
    assert(!console_hosts_save(&loaded));
    loaded = db;
    memset(loaded.hosts[0].link_key, 0, sizeof(loaded.hosts[0].link_key));
    assert(!console_hosts_save(&loaded));
    loaded = db;
    loaded.hosts[0].priority = 0;
    fail_write = true;
    assert(!console_hosts_save(&loaded));
    fail_write = false;
    assert(console_hosts_load(&loaded) && loaded.hosts[0].priority == 2);

    stored[4] = 2; // Unknown schema version.
    unchanged.count = 9;
    assert(!console_hosts_load(&unchanged) && unchanged.count == 9);
    stored[4] = 1;
    --stored_len; // Torn or incompatible record.
    assert(!console_hosts_load(&unchanged) && unchanged.count == 9);

    // An existing record must be kept if its schema is damaged or newer.
    const uint8_t mac[6] = {2, 2, 2, 2, 2, 2};
    const uint8_t key[16] = {3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3};
    assert(!console_hosts_remember_classic(mac, key, 0));
    stored_len = 0;
    assert(console_hosts_remember_classic(mac, key, 0));
    assert(console_hosts_load(&loaded) && loaded.count == 1 &&
           loaded.selected == CONSOLE_HOSTS_AUTO);
    assert(loaded.hosts[0].console_type == CONSOLE_TYPE_UNKNOWN &&
           loaded.hosts[0].wake == CONSOLE_WAKE_NONE &&
           loaded.hosts[0].confirmation == CONSOLE_CONFIRM_NONE);
    assert(!console_hosts_confirm(mac, CONSOLE_TYPE_UNKNOWN, CONSOLE_CONFIRM_OWNER,
                                  CONSOLE_WAKE_NONE));
    assert(!console_hosts_confirm(mac, CONSOLE_TYPE_SWITCH_2, CONSOLE_CONFIRM_NONE,
                                  CONSOLE_WAKE_SWITCH_2));
    assert(!console_hosts_confirm(mac, CONSOLE_TYPE_SWITCH_1, CONSOLE_CONFIRM_OWNER,
                                  CONSOLE_WAKE_SWITCH_2));
    assert(!console_hosts_select(1));
    assert(console_hosts_select(CONSOLE_HOSTS_AUTO));
    assert(console_hosts_select(0));
    assert(console_hosts_remember_classic(mac, key, 0));
    assert(console_hosts_load(&loaded) && loaded.selected == 0);
    assert(console_hosts_select(CONSOLE_HOSTS_AUTO));
    assert(console_hosts_confirm(mac, CONSOLE_TYPE_SWITCH_2, CONSOLE_CONFIRM_OWNER,
                                 CONSOLE_WAKE_SWITCH_2));
    assert(console_hosts_load(&loaded) && loaded.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2 &&
           loaded.hosts[0].confirmation == CONSOLE_CONFIRM_OWNER &&
           loaded.hosts[0].wake == CONSOLE_WAKE_SWITCH_2);
    loaded.hosts[0].console_type = CONSOLE_TYPE_SWITCH_2;
    loaded.hosts[0].wake = CONSOLE_WAKE_SWITCH_2;
    loaded.hosts[0].confirmation = CONSOLE_CONFIRM_USB;
    assert(console_hosts_save(&loaded));
    const unsigned verified_writes = writes;
    assert(console_hosts_confirm(mac, CONSOLE_TYPE_SWITCH_2, CONSOLE_CONFIRM_OWNER,
                                 CONSOLE_WAKE_NONE));
    assert(console_hosts_load(&loaded) && loaded.hosts[0].confirmation == CONSOLE_CONFIRM_USB &&
           loaded.hosts[0].wake == CONSOLE_WAKE_NONE);
    assert(!console_hosts_confirm(mac, CONSOLE_TYPE_SWITCH_1, CONSOLE_CONFIRM_OWNER,
                                  CONSOLE_WAKE_NONE));
    assert(writes == verified_writes + 1 && console_hosts_load(&loaded) &&
           loaded.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2);
    assert(console_hosts_remember_classic(mac, key, 1));
    assert(console_hosts_load(&loaded) && loaded.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2 &&
           loaded.hosts[0].profile == 0);
    loaded.hosts[0].profile = 3; // Owner-assigned profile survives pairing again.
    assert(console_hosts_save(&loaded));
    assert(console_hosts_remember_classic(mac, key, 0));
    assert(console_hosts_load(&loaded) && loaded.hosts[0].profile == 3);
    uint8_t new_key[16];
    memset(new_key, 7, sizeof(new_key));
    assert(console_hosts_remember_classic(mac, new_key, 2));
    assert(console_hosts_load(&loaded) && loaded.hosts[0].console_type == CONSOLE_TYPE_UNKNOWN &&
           loaded.hosts[0].wake == CONSOLE_WAKE_NONE &&
           loaded.hosts[0].confirmation == CONSOLE_CONFIRM_NONE && loaded.hosts[0].profile == 3);

    const uint8_t second_mac[6] = {9, 9, 9, 9, 9, 9};
    const uint8_t third_mac[6] = {10, 10, 10, 10, 10, 10};
    assert(console_hosts_remember_classic(second_mac, key, 0));
    assert(console_hosts_remember_classic(third_mac, key, 0));
    assert(console_hosts_select(2));
    assert(console_hosts_forget_classic(second_mac));
    assert(console_hosts_load(&loaded) && loaded.count == 2 && loaded.selected == 1 &&
           memcmp(loaded.hosts[1].host_mac, third_mac, 6) == 0);
    fail_write = true;
    assert(!console_hosts_forget_classic(third_mac));
    fail_write = false;
    assert(console_hosts_load(&loaded) && loaded.count == 2);
    assert(console_hosts_forget_classic(third_mac));
    assert(console_hosts_load(&loaded) && loaded.count == 1 &&
           loaded.selected == CONSOLE_HOSTS_AUTO);
    assert(!console_hosts_forget_classic(third_mac));
    assert(!console_hosts_forget_legacy_preflight(NULL));
    assert(console_hosts_forget_legacy_preflight(third_mac)); // Already absent.
    fail_write = true;
    assert(!console_hosts_forget_legacy_preflight(mac));
    fail_write = false;
    assert(console_hosts_load(&loaded) && loaded.count == 1);
    assert(console_hosts_forget_legacy_preflight(mac));
    assert(console_hosts_load(&loaded) && loaded.count == 0);
    assert(console_hosts_forget_legacy_preflight(mac));
    stored[4] = 2; // Unknown schema is unusable here, HHL forget still works.
    assert(console_hosts_forget_legacy_preflight(mac));
    stored_len = 0;
    assert(console_hosts_forget_legacy_preflight(mac));

    puts("PASS versioned console host storage and selection");
    return 0;
}
