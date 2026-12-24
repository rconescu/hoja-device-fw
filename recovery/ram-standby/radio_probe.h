#ifndef GCU_R4K_RADIO_PROBE_H
#define GCU_R4K_RADIO_PROBE_H

#include "hardware/i2c.h"

uint16_t radio_probe(i2c_inst_t *bus, uint8_t address, bool (*has_external_power)(void),
                     bool probe_bluetooth);

#endif
