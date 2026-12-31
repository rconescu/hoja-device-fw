#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "hardware/flash.h"
#include "hal/record_hal.h"
#include "hal/rp2040/boot_layout.h"
#include "utilities/console_hosts.h"
#include "utilities/crc32.h"
#include "input/face_sequence_v5.h"

uint8_t virtual_flash[PICO_FLASH_SIZE_BYTES];
static uint32_t tear_after;

typedef struct {
    uint32_t magic;
    uint16_t id;
    uint16_t reserved;
    uint32_t seq;
    uint32_t length;
    uint32_t crc32;
} record_header_s;

static void seed_record(unsigned sector, uint16_t id, uint32_t seq, uint8_t value)
{
    const uint32_t offset = BOOT_LAYOUT_TOP_OFFSET + sector * FLASH_SECTOR_SIZE;
    record_header_s header = {
        .magic = 0x43455248u, .id = id, .reserved = 0xFFFFu,
        .seq = seq, .length = 1, .crc32 = crc32_compute(&value, 1),
    };
    memcpy(virtual_flash + offset, &header, sizeof(header));
    virtual_flash[offset + sizeof(header)] = value;
}

bool flash_hal_write_sector(uint32_t offset, const uint8_t *data, uint32_t len, uint32_t lockout_ms)
{
    assert(offset >= BOOT_LAYOUT_TOP_OFFSET && offset + len <= PICO_FLASH_SIZE_BYTES);
    assert(offset % FLASH_SECTOR_SIZE == 0 && len == FLASH_SECTOR_SIZE && lockout_ms == 100);
    if (tear_after) {
        uint32_t bytes = tear_after;
        tear_after = 0;
        assert(bytes <= len);
        memset(virtual_flash + offset, 0xFF, len);
        memcpy(virtual_flash + offset, data, bytes);
        return true; // The production readback decides whether the record is whole.
    }
    memcpy(virtual_flash + offset, data, len);
    return true;
}

static void expect_record(uint16_t id, uint8_t value)
{
    uint32_t len = 0;
    const uint8_t *record = record_hal_find(id, &len);
    assert(record != NULL && len == 1 && record[0] == value);
}

int main(void)
{
    // A later build may turn the optional features OFF. Their valid records
    // must still occupy sectors during ordinary settings saves.
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    seed_record(0, RECORD_HAL_ID_TURBO, 1, 0xA9);
    seed_record(1, RECORD_HAL_ID_FACE_SEQUENCE, 2, 0xB0);
    seed_record(11, 0, 3, 0x01);
    assert(record_hal_init());
    for (uint8_t value = 2; value < 20; ++value) {
        record_hal_part_s part = {.data = &value, .len = 1};
        assert(record_hal_write(0, &part, 1));
        expect_record(RECORD_HAL_ID_TURBO, 0xA9);
        expect_record(RECORD_HAL_ID_FACE_SEQUENCE, 0xB0);
    }
    assert(RECORD_HAL_IDS == 11);
    assert(record_hal_init()); // reboot with the same feature flags
    expect_record(RECORD_HAL_ID_TURBO, 0xA9);
    expect_record(RECORD_HAL_ID_FACE_SEQUENCE, 0xB0);

    // At maximum allocation, all eleven newest copies and the one spare
    // must fit. A normal settings update cannot evict either optional ID.
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    for (uint16_t id = 0; id < RECORD_HAL_IDS; ++id)
        seed_record(id, id, id + 1u, (uint8_t)(0x40u + id));
    assert(record_hal_init());
    uint8_t replacement = 0xF0;
    record_hal_part_s part = {.data = &replacement, .len = 1};
    assert(record_hal_write(0, &part, 1));
    assert(record_hal_init());
    expect_record(0, replacement);
    for (uint16_t id = 1; id < RECORD_HAL_IDS; ++id)
        expect_record(id, (uint8_t)(0x40u + id));

    // Introducing ID 5 on a controller with only legacy settings and bond
    // records must not evict any active record. An interrupted first host
    // write must leave the legacy state readable after a reset.
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    for (uint16_t id = 0; id <= 7; ++id) {
        if (id != RECORD_HAL_ID_CONSOLE_HOSTS)
            seed_record(id, id, id + 1u, (uint8_t)(0x60u + id));
    }
    assert(record_hal_init());
    assert(record_hal_find(RECORD_HAL_ID_CONSOLE_HOSTS, NULL) == NULL);
    console_hosts_s first_host = {.count = 1, .selected = CONSOLE_HOSTS_AUTO};
    memset(first_host.hosts[0].host_mac, 0x31, sizeof(first_host.hosts[0].host_mac));
    memset(first_host.hosts[0].link_key, 0x51, sizeof(first_host.hosts[0].link_key));
    first_host.hosts[0].console_type = CONSOLE_TYPE_SWITCH_2;
    first_host.hosts[0].wake = CONSOLE_WAKE_SWITCH_2;
    first_host.hosts[0].confirmation = CONSOLE_CONFIRM_OWNER;
    tear_after = RECORD_HAL_HEADER_LEN + 8u;
    assert(!console_hosts_save(&first_host));
    assert(record_hal_init());
    assert(record_hal_find(RECORD_HAL_ID_CONSOLE_HOSTS, NULL) == NULL);
    for (uint16_t id = 0; id <= 7; ++id) {
        if (id != RECORD_HAL_ID_CONSOLE_HOSTS)
            expect_record(id, (uint8_t)(0x60u + id));
    }
    assert(console_hosts_save(&first_host));
    assert(record_hal_init());
    console_hosts_s first_loaded = {0};
    assert(console_hosts_load(&first_loaded));
    assert(memcmp(&first_loaded, &first_host, sizeof(first_host)) == 0);
    for (uint16_t id = 0; id <= 7; ++id) {
        if (id != RECORD_HAL_ID_CONSOLE_HOSTS)
            expect_record(id, (uint8_t)(0x60u + id));
    }

    // Exercise the production host serializer and record pool together over
    // an application-only update. The private top area must remain intact,
    // and an interrupted host save must retain its previous whole copy.
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    assert(record_hal_init());
    console_hosts_s hosts = {.count = 2, .selected = CONSOLE_HOSTS_AUTO};
    for (unsigned i = 0; i < hosts.count; ++i) {
        memset(hosts.hosts[i].host_mac, (int)(0x21u + i), 6);
        memset(hosts.hosts[i].link_key, (int)(0x41u + i), 16);
        hosts.hosts[i].console_type = i ? CONSOLE_TYPE_SWITCH_1 : CONSOLE_TYPE_SWITCH_2;
        hosts.hosts[i].wake = i ? CONSOLE_WAKE_NONE : CONSOLE_WAKE_SWITCH_2;
        hosts.hosts[i].profile = (uint8_t)i;
        hosts.hosts[i].priority = (uint8_t)i;
        hosts.hosts[i].confirmation = CONSOLE_CONFIRM_OWNER;
    }
    assert(console_hosts_save(&hosts));
    uint32_t host_payload_len = 0;
    assert(record_hal_find(RECORD_HAL_ID_CONSOLE_HOSTS, &host_payload_len) != NULL);
    assert(host_payload_len > 8u);
    uint8_t top_before[BOOT_LAYOUT_TOP_SIZE];
    memcpy(top_before, virtual_flash + BOOT_LAYOUT_TOP_OFFSET, sizeof(top_before));
    memset(virtual_flash + BOOT_LAYOUT_APP_OFFSET, 0xA5,
           BOOT_LAYOUT_TOP_OFFSET - BOOT_LAYOUT_APP_OFFSET);
    assert(memcmp(top_before, virtual_flash + BOOT_LAYOUT_TOP_OFFSET,
                  sizeof(top_before)) == 0);
    assert(record_hal_init()); // New application starts and scans old private records.
    console_hosts_s loaded = {0};
    assert(console_hosts_load(&loaded) && memcmp(&loaded, &hosts, sizeof(hosts)) == 0);
    hosts.selected = 1;
    tear_after = RECORD_HAL_HEADER_LEN + 8u; // Host payload and its CRC do not match.
    assert(!console_hosts_save(&hosts));
    assert(record_hal_init());
    assert(console_hosts_load(&loaded) && loaded.selected == CONSOLE_HOSTS_AUTO);
    tear_after = RECORD_HAL_HEADER_LEN + host_payload_len; // Complete record, unused tail absent.
    assert(console_hosts_save(&hosts));
    assert(record_hal_init());
    assert(console_hosts_load(&loaded) && memcmp(&loaded, &hosts, sizeof(hosts)) == 0);
    hosts.selected = 0;
    assert(console_hosts_save(&hosts));
    assert(record_hal_init());
    assert(console_hosts_load(&loaded) && memcmp(&loaded, &hosts, sizeof(hosts)) == 0);

    // Rehearse V4 -> V5 -> exact V4 restoration through the production
    // power-safe record pool, without enabling V5 in controller firmware.
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    assert(record_hal_init());
    const uint8_t keep = 0x5a;
    record_hal_part_s keep_part = {.data = &keep, .len = 1};
    assert(record_hal_write(0, &keep_part, 1));
    macro_v5_mode_policy_s policy = {0};
    const unsigned mode = MACRO_V5_MODE_WII_NUNCHUK;
    policy.digital[mode - 1] = (UINT64_C(1) << INPUT_CODE_SOUTH) |
                               (UINT64_C(1) << INPUT_CODE_EAST);
    policy.analog[mode - 1] = UINT64_C(1) << WII_CODE_NUNCHUK_X_RIGHT;
    macro_v5_record_s candidate = {0};
    candidate.legacy[1].reserved = FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT;
    candidate.legacy[1].count = 1;
    candidate.legacy[1].steps[0].face_mask = 1;
    candidate.legacy[1].steps[0].duration_ms = 100;
    uint8_t next[MACRO_V5_MAX_BYTES];
    size_t next_len = 0;
    assert(macro_v5_encode(&candidate, &policy, next, sizeof(next), &next_len));
    uint8_t old[152];
    memcpy(old, next, sizeof(old));
    old[4] = 4;
    record_hal_part_s old_part = {.data = old, .len = sizeof(old)};
    assert(record_hal_write(RECORD_HAL_ID_FACE_SEQUENCE, &old_part, 1));
    uint8_t flash_before[BOOT_LAYOUT_TOP_SIZE];
    memcpy(flash_before, virtual_flash + BOOT_LAYOUT_TOP_OFFSET,
           sizeof(flash_before));
    uint32_t found_len = 0;
    const uint8_t *found = record_hal_find(RECORD_HAL_ID_FACE_SEQUENCE, &found_len);
    assert(found && found_len == sizeof(old));
    assert(macro_v5_decode(found, found_len, &policy, &candidate));
    assert(memcmp(flash_before, virtual_flash + BOOT_LAYOUT_TOP_OFFSET,
                  sizeof(flash_before)) == 0); // Reading never migrates flash.
    candidate.count = 1;
    macro_v5_assignment_s *entry = &candidate.entries[0];
    entry->profile = 1;
    entry->mode = (uint8_t)mode;
    entry->trigger_code = INPUT_CODE_SOUTH;
    entry->count = 1;
    for (unsigned i = 0; i < FACE_SEQUENCE_MAX_STEPS; ++i)
        entry->steps[i].analog_code = 0xff;
    entry->steps[0].digital_mask = UINT64_C(1) << INPUT_CODE_EAST;
    entry->steps[0].duration_ms = 100;
    assert(macro_v5_encode(&candidate, &policy, next, sizeof(next), &next_len));
    record_hal_part_s next_part = {.data = next, .len = (uint32_t)next_len};
    tear_after = RECORD_HAL_HEADER_LEN + 32u;
    assert(!record_hal_write(RECORD_HAL_ID_FACE_SEQUENCE, &next_part, 1));
    assert(record_hal_init());
    found = record_hal_find(RECORD_HAL_ID_FACE_SEQUENCE, &found_len);
    assert(found && found_len == sizeof(old) && memcmp(found, old, sizeof(old)) == 0);
    macro_v5_record_s recovered_v4 = {0};
    assert(macro_v5_decode(found, found_len, &policy, &recovered_v4) &&
           recovered_v4.count == 0);
    expect_record(0, keep);
    assert(record_hal_write(RECORD_HAL_ID_FACE_SEQUENCE, &next_part, 1));
    assert(record_hal_init());
    found = record_hal_find(RECORD_HAL_ID_FACE_SEQUENCE, &found_len);
    assert(found && found_len == next_len);
    macro_v5_record_s loaded_v5 = {0};
    assert(macro_v5_decode(found, found_len, &policy, &loaded_v5));
    assert(loaded_v5.count == 1 && loaded_v5.entries[0].mode == mode);
    macro_v5_bank_s bank = {0};
    assert(macro_v5_bank_configure(&bank, &loaded_v5, &policy));
    mapper_input_s mapped = {0};
    macro_v5_bank_tick(&bank, 0, 1, mode, true, 0, &mapped);
    macro_v5_bank_tick(&bank, 0, 1, mode, true, 1000, &mapped);
    mapped.presses[INPUT_CODE_SOUTH] = true;
    macro_v5_bank_tick(&bank, 0, 1, mode, true, 2000, &mapped);
    assert(!mapped.presses[INPUT_CODE_SOUTH] && mapped.presses[INPUT_CODE_EAST]);
    assert(record_hal_write(RECORD_HAL_ID_FACE_SEQUENCE, &old_part, 1));
    assert(record_hal_init());
    found = record_hal_find(RECORD_HAL_ID_FACE_SEQUENCE, &found_len);
    assert(found && found_len == sizeof(old) && memcmp(found, old, sizeof(old)) == 0);
    expect_record(0, keep);
    return 0;
}
