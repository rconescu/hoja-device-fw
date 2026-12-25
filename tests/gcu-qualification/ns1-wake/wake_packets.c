#include "wake_packets.h"

#include <string.h>

enum { NS1_LAP_MASK = 0xFFFFFFu };

// Bluetooth BR/EDR sync-word BCH encoding from the LAP. Constants and resulting
// wire values are protocol facts. This code was written for this project.
uint64_t ns1_sync_word(uint32_t lap)
{
    const uint64_t pn = UINT64_C(0x83848D96BBCC54FC);
    const uint64_t generator = UINT64_C(0x585713DA9);
    if (lap > NS1_LAP_MASK)
        return 0;
    uint64_t input = ((lap & 0x800000u) ? 0x13000000u : 0x2C000000u) | lap;
    uint64_t upper = input ^ (pn >> 34);
    uint64_t remainder = upper << 34;
    for (int bit = 63; bit >= 34; --bit)
        if (remainder & (UINT64_C(1) << bit))
            remainder ^= generator << (bit - 34);
    return ((upper << 34) ^ remainder) ^ pn;
}

uint32_t ns1_wake_word(uint32_t lap)
{
    if (lap > NS1_LAP_MASK)
        return 0;
    return ~(uint32_t)ns1_sync_word(lap);
}

uint32_t ns1_phase1_word(uint32_t lap)
{
    uint32_t wake = ns1_wake_word(lap);
    return (wake >> 10) | (wake << 22);
}

bool ns1_parse_phase2(const uint8_t *payload, size_t size,
                      const uint8_t host_bdaddr_le[6], ns1_phase2_s *out)
{
    if (!payload || !host_bdaddr_le || !out || size != 17 ||
        memcmp(payload + 1, host_bdaddr_le, 6) != 0)
        return false;
    ns1_phase2_s decoded = {
        .lt_addr = (uint8_t)(payload[0] & 7u),
        .remote_clock = ((uint32_t)payload[13] | (uint32_t)payload[14] << 8 |
                         (uint32_t)payload[15] << 16 | (uint32_t)(payload[16] & 0x1Fu) << 24) >> 2,
    };
    // LT_ADDR zero is reserved for broadcast, not a piconet ACL address.
    if (!decoded.lt_addr)
        return false;
    *out = decoded;
    return true;
}

bool ns1_make_phase3(const uint8_t own_bdaddr_le[6], uint8_t out[12])
{
    if (!own_bdaddr_le || !out)
        return false;
    memcpy(out, own_bdaddr_le, 6);
    memset(out + 6, 0, 6);
    return true;
}
