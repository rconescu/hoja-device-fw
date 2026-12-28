#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "hardware/flash.h"
#include "hal/record_hal.h"
#include "hal/rp2040/boot_layout.h"
#include "utilities/crc32.h"

uint8_t virtual_flash[PICO_FLASH_SIZE_BYTES];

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
    return 0;
}
