#ifndef GCU_CLASSIC_CAPS_H
#define GCU_CLASSIC_CAPS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    bool truncated_page;
    bool truncated_page_cancel;
    bool csb_transmit;
    bool csb_receive;
    bool start_sync_train;
    bool receive_sync_train;
} gcu_classic_commands_s;

typedef struct {
    bool csb_master;
    bool csb_slave;
    bool sync_train_master;
    bool sync_scan_slave;
} gcu_classic_page2_s;

// HCI Read Local Supported Commands returns exactly 64 command octets after
// the status byte. These are the Bluetooth Core octet/bit assignments.
bool gcu_classic_parse_commands(const uint8_t *data, size_t size,
                                 gcu_classic_commands_s *out);

// HCI Read Local Extended Features returns page, max page and eight octets.
// Reject a response that is not page 2; do not infer capabilities from page 0.
bool gcu_classic_parse_page2(const uint8_t *data, size_t size,
                              gcu_classic_page2_s *out);

#endif
