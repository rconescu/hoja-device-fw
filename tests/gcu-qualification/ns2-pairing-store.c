#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "hal/record_hal.h"
#include "utilities/ns2_pairing_store.h"

static uint8_t slot[64];
static uint32_t slot_len;
static bool slot_valid;
static bool fail_write;
static uint16_t last_id;

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    last_id = id;
    if (!slot_valid)
        return NULL;
    *len = slot_len;
    return slot;
}

bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    last_id = id;
    assert(count == 1 && parts[0].len <= sizeof(slot));
    if (fail_write)
        return false;
    memcpy(slot, parts[0].data, parts[0].len);
    slot_len = parts[0].len;
    slot_valid = true;
    return true;
}

int main(void)
{
    const uint8_t device[6] = {2, 4, 6, 8, 10, 12};
    const uint8_t other_device[6] = {2, 4, 6, 8, 10, 14};
    const uint8_t host[6] = {1, 3, 5, 7, 9, 11};
    const uint8_t new_host[6] = {1, 3, 5, 7, 9, 13};
    const uint8_t key[16] = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16};
    uint8_t got_host[6] = {0};
    uint8_t got_key[16] = {0};

    assert(!ns2_pairing_store_load(device, got_host, got_key));
    assert(ns2_pairing_store_save(device, host, key));
    assert(last_id == RECORD_HAL_ID_NS2_PAIRING && last_id != RECORD_HAL_ID_RADIO);
    assert(ns2_pairing_store_load(device, got_host, got_key));
    assert(memcmp(got_host, host, 6) == 0 && memcmp(got_key, key, 16) == 0);

    // Configuration changes to the GCU address must not reuse a different identity's bond.
    assert(!ns2_pairing_store_load(other_device, got_host, got_key));
    assert(memcmp(got_host, host, 6) == 0 && memcmp(got_key, key, 16) == 0);

    // An interrupted write leaves the prior whole record available.
    fail_write = true;
    assert(!ns2_pairing_store_save(device, new_host, key));
    assert(ns2_pairing_store_load(device, got_host, got_key));
    assert(memcmp(got_host, host, 6) == 0);
    fail_write = false;

    // Truncation and a format change fail closed without copying secret material out.
    slot_len--;
    memset(got_key, 0xA5, sizeof(got_key));
    assert(!ns2_pairing_store_load(device, got_host, got_key));
    for (unsigned i = 0; i < sizeof(got_key); i++)
        assert(got_key[i] == 0xA5);
    slot_len++;
    slot[4] = 0xFF;
    assert(!ns2_pairing_store_load(device, got_host, got_key));
    return 0;
}
