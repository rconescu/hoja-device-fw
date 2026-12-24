#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "identity.h"
#include "settings_shared_types.h"
#include "utilities/crc32.h"

#define FLASH_SIZE 0x100000u
#define SECTOR_SIZE 4096u
#define POOL_FIRST 0xF0000u
#define LEGACY_SETTINGS 0xFD000u
#define RECORD_MAGIC 0x43455248u

static uint8_t flash[FLASH_SIZE];

typedef struct
{
    uint32_t magic;
    uint16_t id;
    uint16_t reserved;
    uint32_t seq;
    uint32_t length;
    uint32_t crc32;
} header_s;

static void put_record(unsigned sector, uint32_t seq, const uint8_t base[6], bool damage)
{
    uint8_t *at = flash + POOL_FIRST + sector * SECTOR_SIZE;
    uint8_t *payload = at + sizeof(header_s);
    memset(payload, 0, 4 + GAMEPAD_CFB_SIZE);
    gamepadConfig_s cfg = {0};
    cfg.gamepad_config_version = CFG_BLOCK_GAMEPAD_VERSION;
    memcpy(cfg.gamepad_mac_address, base, 6);
    memcpy(payload + 4, &cfg, sizeof(cfg));
    header_s h = {
        .magic = RECORD_MAGIC,
        .id = 0,
        .reserved = 0xFFFF,
        .seq = seq,
        .length = 4 + GAMEPAD_CFB_SIZE,
        .crc32 = crc32_compute(payload, 4 + GAMEPAD_CFB_SIZE),
    };
    if (damage)
        h.crc32 ^= 1;
    memcpy(at, &h, sizeof(h));
}

int main(void)
{
    uint8_t mac[6] = {0};
    const uint8_t legacy[6] = {2, 4, 6, 8, 10, 12};
    const uint8_t newer[6] = {2, 4, 6, 8, 10, 20};
    memset(flash, 0xFF, sizeof(flash));
    assert(!gcu_ram_ns2_identity(flash, sizeof(flash) - 1, mac));
    assert(!gcu_ram_ns2_identity(flash, sizeof(flash), mac));

    gamepadConfig_s cfg = {0};
    cfg.gamepad_config_version = CFG_BLOCK_GAMEPAD_VERSION;
    memcpy(cfg.gamepad_mac_address, legacy, 6);
    memcpy(flash + LEGACY_SETTINGS, &cfg, sizeof(cfg));
    assert(gcu_ram_ns2_identity(flash, sizeof(flash), mac) && mac[5] == 14);

    put_record(0, 1, newer, false);
    assert(gcu_ram_ns2_identity(flash, sizeof(flash), mac) && mac[5] == 22);
    put_record(1, 2, legacy, true);
    assert(gcu_ram_ns2_identity(flash, sizeof(flash), mac) && mac[5] == 22);
    put_record(1, 2, legacy, false);
    assert(gcu_ram_ns2_identity(flash, sizeof(flash), mac) && mac[5] == 14);

    // A valid latest record with an invalid identity must not silently use an old one.
    uint8_t invalid[6] = {0};
    put_record(2, 3, invalid, false);
    assert(!gcu_ram_ns2_identity(flash, sizeof(flash), mac));
    return 0;
}
