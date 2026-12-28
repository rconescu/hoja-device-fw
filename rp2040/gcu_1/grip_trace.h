#ifndef GCU_GRIP_TRACE_H
#define GCU_GRIP_TRACE_H

#include <stdbool.h>
#include <stdint.h>

// Diagnostic build only. No addresses, keys, reports or configuration bytes.
enum {
    GCU_GRIP_TRACE_BOOT = 1,
    GCU_GRIP_TRACE_HID_CONTROL,
    GCU_GRIP_TRACE_HID_DISCONNECT,
    GCU_GRIP_TRACE_GAP_DISCONNECT,
    GCU_GRIP_TRACE_CONNECT_FAILED,
    GCU_GRIP_TRACE_SHUTDOWN,
    GCU_GRIP_TRACE_GRACE_BEGIN,
    GCU_GRIP_TRACE_GRACE_END,
    GCU_GRIP_TRACE_HID_CHANNEL_CLOSE,
};

void gcu_grip_trace_init(void);
// aux is the ACL handle for HID/GAP events, or the channel status for a
// failed connection. It contains no peer address or pairing data.
void gcu_grip_trace_note(uint8_t event, uint8_t detail, uint16_t aux);
// Pages 0..2, each a 64-byte WebUSB report. The sequence must match on all
// pages; otherwise the reader retries a whole snapshot.
bool gcu_grip_trace_page(uint8_t page, uint8_t out[64]);

#endif
