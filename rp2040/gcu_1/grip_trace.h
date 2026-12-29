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
    GCU_GRIP_TRACE_WAKE_STAGE,
};

// Wake-stage details are diagnostic-only, contain no host identity or key,
// and never alter the normal yellow advertising / white reconnect cues.
enum {
    GCU_WAKE_TRACE_MODE = 1,
    GCU_WAKE_TRACE_POWER_SNAPSHOT,
    GCU_WAKE_TRACE_CLASSIC_BOND,
    GCU_WAKE_TRACE_NATIVE_BOND,
    GCU_WAKE_TRACE_PMIC_SOURCE,
    GCU_WAKE_TRACE_HOST_CHOICE,
    GCU_WAKE_TRACE_BATTERY_RELEASE_POWER,
    GCU_WAKE_TRACE_BATTERY_RESERVE,
    GCU_WAKE_TRACE_WAKE_RELEASE_POWER,
    GCU_WAKE_TRACE_RADIO_START,
    GCU_WAKE_TRACE_HCI_IDENTITY_UNCONFIRMED,
    GCU_WAKE_TRACE_ADV_PARAMETERS,
    GCU_WAKE_TRACE_ADV_DATA,
    GCU_WAKE_TRACE_ADV_ENABLE,
    GCU_WAKE_TRACE_ADV_STARTED,
};

void gcu_grip_trace_init(void);
// aux is the ACL handle for HID/GAP events, or the channel status for a
// failed connection. It contains no peer address or pairing data.
void gcu_grip_trace_note(uint8_t event, uint8_t detail, uint16_t aux);
// Pages 0..2, each a 64-byte WebUSB report. The sequence must match on all
// pages; otherwise the reader retries a whole snapshot.
bool gcu_grip_trace_page(uint8_t page, uint8_t out[64]);

#if defined(HOJA_GCU_R4K_GRIP_VISUAL) && HOJA_GCU_R4K_GRIP_VISUAL
// One diagnostic blink after a short settle window, only while still powered.
// This never delays ordinary or manual battery shutdown.
void gcu_grip_trace_visual_task(uint32_t now_us);
#endif

#endif
