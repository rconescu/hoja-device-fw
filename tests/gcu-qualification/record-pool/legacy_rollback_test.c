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

bool flash_hal_write_sector(uint32_t offset, const uint8_t *data, uint32_t len,
                           uint32_t lockout_ms)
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
    // Model a rollback application whose pool schema only recognizes IDs 0-8.
    assert(RECORD_HAL_IDS == 9);
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    for (uint16_t id = 0; id < RECORD_HAL_IDS; ++id)
        seed_record(id, id, id + 1u, (uint8_t)(0x40u + id));
    assert(record_hal_init());
    for (uint8_t value = 1; value < 40; ++value) {
        record_hal_part_s part = {.data = &value, .len = 1};
        assert(record_hal_write(0, &part, 1));
        assert(record_hal_init());
        expect_record(RECORD_HAL_ID_CONSOLE_HOSTS, 0x45u);
    }

    // ID 9 and ID 10 can exist after using target-only automation. A
    // schema-9 rollback does not reserve them: its next settings save can
    // reuse their sectors. The installer must not promise full preservation.
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    for (uint16_t id = 0; id < 11; ++id)
        seed_record(id, id, id + 1u, (uint8_t)(0x60u + id));
    assert(record_hal_init());
    expect_record(RECORD_HAL_ID_CONSOLE_HOSTS, 0x65u);
    const uint8_t value = 0xA5u;
    record_hal_part_s part = {.data = &value, .len = 1};
    assert(record_hal_write(0, &part, 1));
    assert(record_hal_init());
    expect_record(RECORD_HAL_ID_CONSOLE_HOSTS, 0x65u);
    const uint32_t optional_offset = BOOT_LAYOUT_TOP_OFFSET + 9u * FLASH_SECTOR_SIZE;
    const record_header_s *former_optional =
        (const record_header_s *)(virtual_flash + optional_offset);
    assert(former_optional->id == 0); // ID 9 was overwritten by a settings save.
    return 0;
}
