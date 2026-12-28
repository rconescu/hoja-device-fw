#ifndef GCU_NS1_ESP32_CONTROLLER_PROBE_H
#define GCU_NS1_ESP32_CONTROLLER_PROBE_H

#include <stdbool.h>
#include <stdint.h>

// Isolated ESP32 diagnostic. These are observations of initialized state,
// not proof of raw CSB receive, transmit timing or Switch 1 wake support.
typedef struct {
    uint16_t chip_revision;
    bool controller_enabled;
    bool csb_rx_idle;
    bool csb_tx_idle;
    bool function_table_in_dram;
    bool hci_register_hook_installed;
    bool lc_start_hook_installed;
} ns1_controller_probe_result_t;

bool ns1_controller_probe(ns1_controller_probe_result_t *result);
void ns1_controller_probe_log(void);

#endif
