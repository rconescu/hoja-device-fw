#include "wake_session.h"

#include <string.h>

static bool usable_address(const uint8_t address[6])
{
    bool zero = true;
    bool broadcast = true;
    for (unsigned i = 0; i < 6; ++i) {
        zero &= address[i] == 0;
        broadcast &= address[i] == 0xff;
    }
    return !zero && !broadcast;
}

bool ns1_wake_session_begin(ns1_wake_session_t *session,
                            const ns1_wake_admission_t *admission,
                            uint32_t now_ms, uint32_t budget_ms)
{
    if (!session || !admission || session->state != NS1_SESSION_IDLE ||
        !admission->confirmed_switch1 || !admission->bond_matches_selection ||
        !admission->gameplay_radio_quiescent || !admission->wake_enabled ||
        !admission->selection_epoch || !budget_ms || budget_ms > 15000u ||
        !usable_address(admission->selected_host) || !usable_address(admission->own_radio) ||
        memcmp(admission->selected_host, admission->own_radio, 6) == 0)
        return false;
    memcpy(session->selected_host, admission->selected_host, 6);
    memcpy(session->own_radio, admission->own_radio, 6);
    session->selection_epoch = admission->selection_epoch;
    session->started_ms = now_ms;
    session->budget_ms = budget_ms;
    session->phase2 = (ns1_phase2_s){0};
    session->phase2_rx_us = 0;
    session->phase2_local_clock = 0;
    session->state = NS1_SESSION_WAKE_ACTIVE;
    return true;
}

bool ns1_wake_session_expire(ns1_wake_session_t *session, uint32_t now_ms,
                             uint32_t current_selection_epoch)
{
    if (!session || session->state < NS1_SESSION_WAKE_ACTIVE ||
        session->state > NS1_SESSION_HANDOFF_ACTIVE)
        return false;
    if (current_selection_epoch == session->selection_epoch &&
        (uint32_t)(now_ms - session->started_ms) < session->budget_ms)
        return false;
    session->state = NS1_SESSION_STOP_REQUIRED;
    return true;
}

bool ns1_wake_session_phase2(ns1_wake_session_t *session, const uint8_t *packet,
                             size_t size, uint32_t now_ms, uint32_t rx_us,
                             uint32_t local_clock_at_rx,
                             uint32_t current_selection_epoch)
{
    if (!session || (session->state != NS1_SESSION_WAKE_ACTIVE &&
                     session->state != NS1_SESSION_PHASE3_READY) ||
        ns1_wake_session_expire(session, now_ms, current_selection_epoch))
        return false;
    ns1_phase2_s decoded;
    if (!ns1_parse_phase2(packet, size, session->selected_host, &decoded))
        return false;
    // A repeated response supersedes the previous sample only when its RF
    // receive timestamp advances. The caller must obtain this from the
    // controller, not from the delayed host callback.
    if (session->state == NS1_SESSION_PHASE3_READY &&
        (int32_t)(rx_us - session->phase2_rx_us) <= 0)
        return false;
    session->phase2 = decoded;
    session->phase2_rx_us = rx_us;
    session->phase2_local_clock = local_clock_at_rx;
    session->state = NS1_SESSION_PHASE3_READY;
    return true;
}

bool ns1_wake_session_phase3(ns1_wake_session_t *session, uint8_t out[12],
                             ns1_phase3_timing_t *timing, uint32_t now_ms,
                             uint32_t now_us,
                             uint32_t current_selection_epoch)
{
    if (!session || session->state != NS1_SESSION_PHASE3_READY || !out || !timing)
        return false;
    // Phase 3 RF transmission starts 634 us after the latest Phase 2 RX.
    // A callback arriving after that instant cannot be rescued by a later
    // transmit; stop rather than sending a mistimed identity packet.
    if (current_selection_epoch != session->selection_epoch ||
        (uint32_t)(now_ms - session->started_ms) >= session->budget_ms ||
        (uint32_t)(now_us - session->phase2_rx_us) > 634u) {
        session->state = NS1_SESSION_STOP_REQUIRED;
        return false;
    }
    if (!ns1_make_phase3(session->own_radio, out))
        return false;
    *timing = (ns1_phase3_timing_t){
        .response = session->phase2,
        .local_clock_at_rx = session->phase2_local_clock,
        .rx_us = session->phase2_rx_us,
        .phase3_tx_us = session->phase2_rx_us + 634u,
    };
    session->state = NS1_SESSION_HANDOFF_ACTIVE;
    return true;
}

void ns1_wake_session_end(ns1_wake_session_t *session)
{
    if (session && session->state >= NS1_SESSION_WAKE_ACTIVE &&
        session->state <= NS1_SESSION_HANDOFF_ACTIVE)
        session->state = NS1_SESSION_STOP_REQUIRED;
}

void ns1_wake_session_radio_stopped(ns1_wake_session_t *session, bool clean)
{
    if (session && session->state == NS1_SESSION_STOP_REQUIRED)
        session->state = clean ? NS1_SESSION_BRIDGE_REQUIRED : NS1_SESSION_RESET_REQUIRED;
}

void ns1_wake_session_bridge_started(ns1_wake_session_t *session, bool clean)
{
    if (session && session->state == NS1_SESSION_BRIDGE_REQUIRED)
        session->state = clean ? NS1_SESSION_BRIDGE_READY : NS1_SESSION_RESET_REQUIRED;
}

bool ns1_wake_session_rearm(ns1_wake_session_t *session,
                            bool gameplay_radio_quiescent)
{
    if (!session || session->state != NS1_SESSION_BRIDGE_READY ||
        !gameplay_radio_quiescent)
        return false;
    // The previous host response and timestamps must never be reused by the
    // next wake attempt, even when it targets the same console.
    memset(session, 0, sizeof(*session));
    return true;
}
