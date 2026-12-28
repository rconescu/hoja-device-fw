#ifndef GCU_NS1_WAKE_SESSION_H
#define GCU_NS1_WAKE_SESSION_H

#include "wake_packets.h"

// Source-only admission and handoff policy. No controller registers, HCI
// commands, pairing secrets or RF operations are accessed by this module.
typedef enum {
    NS1_SESSION_IDLE,
    NS1_SESSION_WAKE_ACTIVE,
    NS1_SESSION_PHASE3_READY,
    NS1_SESSION_HANDOFF_ACTIVE,
    NS1_SESSION_STOP_REQUIRED,
    NS1_SESSION_BRIDGE_REQUIRED,
    NS1_SESSION_BRIDGE_READY,
    NS1_SESSION_RESET_REQUIRED,
} ns1_session_state_t;

typedef struct {
    ns1_session_state_t state;
    uint8_t selected_host[6];
    uint8_t own_radio[6];
    uint32_t selection_epoch;
    uint32_t started_ms;
    uint32_t budget_ms;
    ns1_phase2_s phase2;
    uint32_t phase2_rx_us;
    uint32_t phase2_local_clock;
} ns1_wake_session_t;

typedef struct {
    ns1_phase2_s response;
    uint32_t local_clock_at_rx;
    uint32_t rx_us;
    uint32_t phase3_tx_us;
} ns1_phase3_timing_t;

typedef struct {
    bool confirmed_switch1;
    bool bond_matches_selection;
    bool gameplay_radio_quiescent;
    bool wake_enabled;
    uint32_t selection_epoch;
    uint8_t selected_host[6];
    uint8_t own_radio[6];
} ns1_wake_admission_t;

bool ns1_wake_session_begin(ns1_wake_session_t *session,
                            const ns1_wake_admission_t *admission,
                            uint32_t now_ms, uint32_t budget_ms);
bool ns1_wake_session_expire(ns1_wake_session_t *session, uint32_t now_ms,
                             uint32_t current_selection_epoch);
bool ns1_wake_session_phase2(ns1_wake_session_t *session, const uint8_t *packet,
                             size_t size, uint32_t now_ms, uint32_t rx_us,
                             uint32_t local_clock_at_rx,
                             uint32_t current_selection_epoch);
bool ns1_wake_session_phase3(ns1_wake_session_t *session, uint8_t out[12],
                             ns1_phase3_timing_t *timing, uint32_t now_ms,
                             uint32_t now_us,
                             uint32_t current_selection_epoch);
void ns1_wake_session_end(ns1_wake_session_t *session);
void ns1_wake_session_radio_stopped(ns1_wake_session_t *session, bool clean);
void ns1_wake_session_bridge_started(ns1_wake_session_t *session, bool clean);
// Begin another cycle only after the bridge has returned successfully and
// gameplay has released the radio. A failed handoff requires a real reset.
bool ns1_wake_session_rearm(ns1_wake_session_t *session,
                             bool gameplay_radio_quiescent);

#endif
