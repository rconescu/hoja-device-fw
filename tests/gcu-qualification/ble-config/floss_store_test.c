#include <assert.h>
#include <string.h>

#include "../../../library/HOJA-LIB-RP2040/src/hal/rp2040/floss_store.c"

_Static_assert(sizeof(bt_store_entry_s) == 68, "Pairing entry layout changed");
_Static_assert(sizeof(bt_store_image_s) == 1104, "Pairing image layout changed");
_Static_assert(BT_STORE_IMAGE_BYTES == 1280, "Pairing flash length changed");

uint8_t virtual_flash[PICO_FLASH_SIZE_BYTES];
static bool fail_write;
static bool silent_drop_write;
static bool write_then_fail;
static bool partial_write;
static unsigned write_count;

bool flash_hal_write_sector(uint32_t offset, const uint8_t *data, uint32_t len, uint32_t lockout_ms)
{
    assert(offset == BT_STORE_OFFSET && len == BT_STORE_IMAGE_BYTES);
    assert(lockout_ms == BT_STORE_LOCKOUT_MS);
    ++write_count;
    if (fail_write)
        return false;
    if (silent_drop_write)
        return true;
    memset(&virtual_flash[offset], 0xFF, FLASH_SECTOR_SIZE);
    if (partial_write)
    {
        memcpy(&virtual_flash[offset], data, 32);
        return false;
    }
    memcpy(&virtual_flash[offset], data, len);
    return !write_then_fail;
}

static void expect_value(uint16_t key, const char *value)
{
    char readback[BT_STORE_VALUE_MAX] = {0};
    int n = floss_hal_store_read(key, readback, sizeof(readback));
    assert(n == (int)strlen(value) && memcmp(readback, value, n) == 0);
}

int main(void)
{
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    fail_write = true;
    assert(floss_hal_store_write(7, "new", 3) == FLOSS_ERR_IO);
    assert(floss_hal_store_read(7, (char[8]){0}, 8) == FLOSS_ERR_NOT_FOUND);
    assert(write_count == 1);

    fail_write = false;
    assert(floss_hal_store_write(7, "old", 3) == FLOSS_OK);
    expect_value(7, "old");
    assert(floss_hal_store_write(7, "old", 3) == FLOSS_OK && write_count == 2);

    // The HAL claims success but the flash image did not change.
    silent_drop_write = true;
    assert(floss_hal_store_write(7, "phantom", 7) == FLOSS_ERR_IO);
    expect_value(7, "old");
    silent_drop_write = false;

    // The command can report failure after a complete durable program. The
    // live RAM image must then match what the next boot will observe.
    write_then_fail = true;
    assert(floss_hal_store_write(7, "new", 3) == FLOSS_ERR_IO);
    expect_value(7, "new");
    write_then_fail = false;
    assert(floss_hal_store_write(7, "old", 3) == FLOSS_OK);

    fail_write = true;
    assert(floss_hal_store_write(7, "changed", 7) == FLOSS_ERR_IO);
    expect_value(7, "old");
    assert(floss_hal_store_delete(7) == FLOSS_ERR_IO);
    expect_value(7, "old");

    // A fresh startup must see the same record the RAM mirror exposed.
    _bt_store_loaded = false;
    memset(&_bt_store, 0, sizeof(_bt_store));
    expect_value(7, "old");
    fail_write = false;
    assert(floss_hal_store_delete(7) == FLOSS_OK);
    assert(floss_hal_store_read(7, (char[8]){0}, 8) == FLOSS_ERR_NOT_FOUND);
    _bt_store_loaded = false;
    memset(&_bt_store, 0, sizeof(_bt_store));
    assert(floss_hal_store_read(7, (char[8]){0}, 8) == FLOSS_ERR_NOT_FOUND);

    // A partially programmed sector must not be mistaken for the old RAM
    // image or overwritten by another pairing attempt in the same session.
    partial_write = true;
    assert(floss_hal_store_write(8, "bond", 4) == FLOSS_ERR_IO);
    assert(floss_hal_store_read(8, (char[8]){0}, 8) == FLOSS_ERR_IO);
    assert(floss_hal_store_write(9, "other", 5) == FLOSS_ERR_IO);
    partial_write = false;
    _bt_store_loaded = false;
    _bt_store_fault = false; // simulated reboot; damaged current-format header is detected again
    assert(floss_hal_store_read(8, (char[8]){0}, 8) == FLOSS_ERR_IO);

    // The unchanged v1 format has sixteen slots. Exhaustion must return a
    // bounded error without evicting a pairing key or damaging flash.
    memset(virtual_flash, 0xFF, sizeof(virtual_flash));
    _bt_store_loaded = false;
    _bt_store_fault = false;
    for (uint16_t key = 0; key < BT_STORE_ENTRIES; ++key)
    {
        uint8_t value = (uint8_t)key;
        assert(floss_hal_store_write(key, &value, 1) == FLOSS_OK);
    }
    uint8_t extra = 99;
    assert(floss_hal_store_write(BT_STORE_ENTRIES, &extra, 1) == FLOSS_ERR_NOMEM);
    for (uint16_t key = 0; key < BT_STORE_ENTRIES; ++key)
    {
        uint8_t value = 0xFF;
        assert(floss_hal_store_read(key, &value, 1) == 1 && value == key);
    }
    assert(floss_hal_store_delete(0) == FLOSS_OK);
    assert(floss_hal_store_write(BT_STORE_ENTRIES, &extra, 1) == FLOSS_OK);
    _bt_store_loaded = false;
    memset(&_bt_store, 0, sizeof(_bt_store));
    extra = 0;
    assert(floss_hal_store_read(BT_STORE_ENTRIES, &extra, 1) == 1 && extra == 99);
    return 0;
}
