#ifndef GCU_R4K_RADIO_PROBE_H
#define GCU_R4K_RADIO_PROBE_H

#include <stdbool.h>
#include <stdint.h>
#if defined(GCU_WAKE_RADIO_HOST_TEST)
typedef struct { unsigned unused; } i2c_inst_t;
#else
#include "hardware/i2c.h"
#endif

typedef enum {
    RADIO_PROBE_BATTERY,
    RADIO_PROBE_INITIATOR,
    RADIO_PROBE_PERIPHERAL,
    RADIO_PROBE_COEXISTENCE,
    RADIO_PROBE_POST_BLE,
    RADIO_PROBE_CLASSIC_FEATURES,
    RADIO_PROBE_NS2_WAKE,
} radio_probe_mode_t;

typedef struct {
    int radio_start_status;
    int advertising_parameters_status;
    int advertising_data_status;
    int advertising_enable_status;
    bool radio_identity_matches;
    bool power_interrupted;
    bool connected;
    int connection_status;
    uint16_t connection_interval_units;
    uint8_t disconnect_reason;
    unsigned hci_events;
    unsigned good_frames;
} radio_wake_result_t;

uint16_t radio_probe(i2c_inst_t *bus, uint8_t address, bool (*power_source_valid)(void),
                     radio_probe_mode_t mode);

bool radio_probe_ns2_wake(i2c_inst_t *bus, uint8_t address, bool (*power_source_valid)(void),
                          const uint8_t own_mac[6], const uint8_t host_mac[6],
                          radio_wake_result_t *result);

#endif
