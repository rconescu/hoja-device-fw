#ifndef GCU_RAM_NS2_IDENTITY_H
#define GCU_RAM_NS2_IDENTITY_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// Read a validated, installed GCU R4K base MAC and derive its native GameCube mode MAC.
// flash points to the complete 1 MB XIP image. No flash write API is used.
bool gcu_ram_ns2_identity(const uint8_t *flash, size_t len, uint8_t own_mac[6]);

#endif
