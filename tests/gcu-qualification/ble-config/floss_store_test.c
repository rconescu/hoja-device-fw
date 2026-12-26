#include <assert.h>
#include <string.h>

#include "../../../library/HOJA-LIB-RP2040/src/hal/rp2040/floss_store.c"

_Static_assert(sizeof(bt_store_entry_s) == 68, "Pairing entry layout changed");
_Static_assert(sizeof(bt_store_image_s) == 1104, "Pairing image layout changed");
_Static_assert(BT_STORE_IMAGE_BYTES == 1280, "Pairing flash length changed");

uint8_t virtual_flash[PICO_FLASH_SIZE_BYTES];
static bool fail_write;
static bool silent_drop_write;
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
    memcpy(&virtual_flash[offset], data, len);
    return true;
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
    return 0;
}
