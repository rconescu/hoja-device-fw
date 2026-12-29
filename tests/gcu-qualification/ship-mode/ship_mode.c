// Exercise the production BQ25180 ship command with short I2C writes.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "hoja.h"
#include "hal/i2c_hal.h"

static const hoja_config_s config = {.battery = {.i2c_instance = 1}};
static int replies[20];
static unsigned reply_count, writes;

const hoja_config_s *hoja_config_get(void) { return &config; }
void sys_hal_sleep_ms(uint32_t milliseconds) { (void)milliseconds; }
int i2c_hal_write_read_timeout_us(uint8_t bus, uint8_t address,
                                  const uint8_t *write, unsigned write_length,
                                  uint8_t *read, unsigned read_length,
                                  uint32_t timeout_us)
{
    (void)bus; (void)address; (void)write; (void)write_length;
    (void)read; (void)read_length; (void)timeout_us;
    return -1;
}
int i2c_hal_write_timeout_us(uint8_t bus, uint8_t address, const uint8_t *data,
                             unsigned length, bool no_stop, uint32_t timeout_us)
{
    assert(bus == 1 && address == 0x6a && length == 2 && !no_stop);
    assert(timeout_us == 16000 && data[0] == 0x09 && data[1] == 0x49);
    assert(writes < 20 && writes < reply_count);
    return replies[writes++];
}

#include "../../../library/HOJA-LIB-RP2040/src/drivers/battery/bq25180.c"

static void scenario(const int *values, unsigned count, bool succeeds, unsigned expected_writes)
{
    assert(count <= 20);
    memset(replies, 0, sizeof(replies));
    memcpy(replies, values, count * sizeof(*values));
    reply_count = count;
    writes = 0;
    assert(battery_driver_set_ship_mode() == succeeds);
    assert(writes == expected_writes);
}

int main(void)
{
    const int immediate[] = {2};
    const int transient[] = {-1, 1, 0, 2};
    int short_all[20];
    int error_all[20];
    for (unsigned i = 0; i < 20; ++i) {
        short_all[i] = 1;
        error_all[i] = -1;
    }
    scenario(immediate, 1, true, 1);
    scenario(transient, 4, true, 4);
    scenario(short_all, 20, false, 20);
    scenario(error_all, 20, false, 20);
    puts("PASS production BQ25180 bounded ship-mode retries");
}
