#ifndef GCU_WAKE_RADIO_HOST_SHIM_H
#define GCU_WAKE_RADIO_HOST_SHIM_H

#include <stdbool.h>
#include <stdint.h>
#include "drivers/bluetooth/hlink.h"

#define BLUETOOTH_DRIVER_BATMON_ADC_GPIO 36
#define NS2_ADV_DATA_MAX_SIZE 31u
#define NS2_DEVTYPE_GC 1
#define NS2_TRANSPORT_BLE 1
#define NS2_CONFIG_OK 0

typedef struct { unsigned enable, tar; } i2c_hw_t;
typedef uint64_t absolute_time_t;
typedef struct {
    int type, transport;
    uint8_t device_mac[6], host_mac[6];
} ns2_device_config_s;

uint32_t i2c_init(i2c_inst_t *, uint32_t);
i2c_hw_t *i2c_get_hw(i2c_inst_t *);
void sleep_ms(uint32_t);
uint32_t time_us_32(void);
absolute_time_t make_timeout_time_ms(uint32_t);
bool time_reached(absolute_time_t);
int ns2_api_init(const ns2_device_config_s *);
uint8_t ns2_api_get_advertisement(uint8_t *, bool);
void wake_radio_test_exchange(void);

#endif
