#include "identity.h"

#include <string.h>

#include "settings_shared_types.h"
#include "utilities/crc32.h"

#define FLASH_BYTES      0x100000u
#define TOP_BYTES        0x10000u
#define SECTOR_BYTES     4096u
#define POOL_FIRST       (FLASH_BYTES - TOP_BYTES)
#define POOL_SECTORS     12u
#define LEGACY_SETTINGS  (FLASH_BYTES - 3u * SECTOR_BYTES)
#define RECORD_MAGIC     0x43455248u // HREC

typedef struct
{
    uint32_t magic;
    uint16_t id;
    uint16_t reserved;
    uint32_t seq;
    uint32_t length;
    uint32_t crc32;
} record_header_s;

_Static_assert(sizeof(record_header_s) == 20, "R4K record header format changed");

static bool valid_base_mac(const uint8_t *mac)
{
    bool any = false;
    for (unsigned i = 0; i < 6; i++)
        any |= mac[i] != 0 && mac[i] != 0xFF;
    return any && (mac[0] & 1u) == 0;
}

bool gcu_ram_ns2_identity(const uint8_t *flash, size_t len, uint8_t own_mac[6])
{
    if (!flash || !own_mac || len != FLASH_BYTES)
        return false;
    const uint8_t *settings = NULL;
    uint32_t newest = 0;
    for (uint32_t i = 0; i < POOL_SECTORS; i++)
    {
        record_header_s h;
        const uint8_t *sector = flash + POOL_FIRST + i * SECTOR_BYTES;
        memcpy(&h, sector, sizeof(h));
        if (h.magic != RECORD_MAGIC || h.id != 0 || h.length < 4u + GAMEPAD_CFB_SIZE ||
            h.length > SECTOR_BYTES - sizeof(h))
            continue;
        const uint8_t *payload = sector + sizeof(h);
        if (crc32_compute(payload, h.length) != h.crc32)
            continue;
        if (!settings || h.seq > newest)
        {
            newest = h.seq;
            settings = payload + 4; // profiles_global_head_s, then settings_live_s
        }
    }
    if (!settings)
        settings = flash + LEGACY_SETTINGS;
    gamepadConfig_s gamepad;
    memcpy(&gamepad, settings, sizeof(gamepad));
    if (gamepad.gamepad_config_version != CFG_BLOCK_GAMEPAD_VERSION ||
        !valid_base_mac(gamepad.gamepad_mac_address))
        return false;
    memcpy(own_mac, gamepad.gamepad_mac_address, 6);
    own_mac[5] += 2u; // transport_mode_mac(..., CORE_REPORTFORMAT_SLIPPI)
    return true;
}
