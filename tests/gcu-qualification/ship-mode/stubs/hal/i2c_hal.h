#ifndef TEST_I2C_HAL_H
#define TEST_I2C_HAL_H
#include <stdbool.h>
#include <stdint.h>
int i2c_hal_write_timeout_us(uint8_t bus, uint8_t address, const uint8_t *data,
                             unsigned length, bool no_stop, uint32_t timeout_us);
int i2c_hal_write_read_timeout_us(uint8_t bus, uint8_t address,
                                  const uint8_t *write, unsigned write_length,
                                  uint8_t *read, unsigned read_length,
                                  uint32_t timeout_us);
#endif
