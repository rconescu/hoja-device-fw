#ifndef GCU_R4K_RADIO_PROBE_H
#define GCU_R4K_RADIO_PROBE_H

#include "hardware/i2c.h"

typedef enum {
    RADIO_PROBE_BATTERY,
    RADIO_PROBE_INITIATOR,
    RADIO_PROBE_PERIPHERAL,
    RADIO_PROBE_COEXISTENCE,
    RADIO_PROBE_POST_BLE,
} radio_probe_mode_t;

uint16_t radio_probe(i2c_inst_t *bus, uint8_t address, bool (*power_source_valid)(void),
                     radio_probe_mode_t mode);

#endif
