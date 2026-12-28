#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "wake_session.h"

static ns1_wake_admission_t admission(void)
{
    return (ns1_wake_admission_t){
        .confirmed_switch1 = true, .bond_matches_selection = true,
        .gameplay_radio_quiescent = true, .wake_enabled = true,
        .selection_epoch = 7,
        .selected_host = {0x25, 0x34, 0x90, 0x08, 0xf7, 0x54},
        .own_radio = {1, 2, 3, 4, 5, 6},
    };
}

static void test_admission(void)
{
    ns1_wake_session_t s = {0};
    ns1_wake_admission_t a = admission();
    assert(!ns1_wake_session_begin(&s, &a, 10, 0));
    assert(!ns1_wake_session_begin(&s, &a, 10, 15001));
    a.confirmed_switch1 = false;
    assert(!ns1_wake_session_begin(&s, &a, 10, 2000));
    a = admission(); a.bond_matches_selection = false;
    assert(!ns1_wake_session_begin(&s, &a, 10, 2000));
    a = admission(); a.gameplay_radio_quiescent = false;
    assert(!ns1_wake_session_begin(&s, &a, 10, 2000));
    a = admission(); a.selection_epoch = 0;
    assert(!ns1_wake_session_begin(&s, &a, 10, 2000));
    a = admission(); memcpy(a.own_radio, a.selected_host, 6);
    assert(!ns1_wake_session_begin(&s, &a, 10, 2000));
    a = admission();
    assert(ns1_wake_session_begin(&s, &a, 10, 2000));
    assert(!ns1_wake_session_begin(&s, &a, 10, 2000));
}

static void test_handoff(void)
{
    ns1_wake_session_t s = {0};
    ns1_wake_admission_t a = admission();
    assert(ns1_wake_session_begin(&s, &a, 100, 2000));
    uint8_t reply[17] = {0};
    reply[0] = 5;
    memcpy(reply + 1, a.selected_host, 6);
    reply[13] = 0x34; reply[14] = 0x12;
    reply[15] = 0x56; reply[16] = 0x1a;
    reply[1] ^= 1;
    assert(!ns1_wake_session_phase2(&s, reply, sizeof(reply), 200, 200000, 101, 7));
    assert(s.state == NS1_SESSION_WAKE_ACTIVE);
    reply[1] ^= 1;
    assert(ns1_wake_session_phase2(&s, reply, sizeof(reply), 200, 200000, 101, 7));
    assert(!ns1_wake_session_phase2(&s, reply, sizeof(reply), 200, 199999, 100, 7));
    reply[1] ^= 1;
    assert(!ns1_wake_session_phase2(&s, reply, sizeof(reply), 204, 203750, 105, 7));
    reply[1] ^= 1;
    reply[13] = 0x35;
    assert(ns1_wake_session_phase2(&s, reply, sizeof(reply), 204, 203750, 105, 7));
    uint8_t phase3[12] = {0};
    ns1_phase3_timing_t timing = {0};
    assert(ns1_wake_session_phase3(&s, phase3, &timing, 204, 204384, 7));
    assert(timing.response.lt_addr == 5 && timing.response.remote_clock != 0 &&
           timing.local_clock_at_rx == 105 && timing.rx_us == 203750 &&
           timing.phase3_tx_us == 204384 &&
           memcmp(phase3, a.own_radio, 6) == 0);
    ns1_wake_session_end(&s);
    assert(s.state == NS1_SESSION_STOP_REQUIRED);
    ns1_wake_session_radio_stopped(&s, true);
    assert(s.state == NS1_SESSION_BRIDGE_REQUIRED);
    ns1_wake_session_bridge_started(&s, true);
    assert(s.state == NS1_SESSION_BRIDGE_READY);
    assert(!ns1_wake_session_rearm(&s, false));
    assert(!ns1_wake_session_begin(&s, &a, 300, 2000));
    assert(ns1_wake_session_rearm(&s, true));
    assert(s.state == NS1_SESSION_IDLE);
    assert(s.selection_epoch == 0 && s.phase2_rx_us == 0 &&
           s.phase2_local_clock == 0 &&
           memcmp(s.selected_host, (uint8_t[6]){0}, 6) == 0 &&
           memcmp(s.own_radio, (uint8_t[6]){0}, 6) == 0);
    assert(ns1_wake_session_begin(&s, &a, 300, 2000));
    assert(s.selection_epoch == a.selection_epoch &&
           memcmp(s.selected_host, a.selected_host, 6) == 0);
    assert(ns1_wake_session_phase2(&s, reply, sizeof(reply), 301, 301000, 202, 7));
    assert(ns1_wake_session_phase3(&s, phase3, &timing, 301, 301634, 7));
    assert(timing.rx_us == 301000 && timing.local_clock_at_rx == 202);
    ns1_wake_session_end(&s);
    ns1_wake_session_radio_stopped(&s, true);
    ns1_wake_session_bridge_started(&s, true);
    assert(ns1_wake_session_rearm(&s, true));
}

static void test_fail_closed(void)
{
    ns1_wake_admission_t a = admission();
    ns1_wake_session_t s = {0};
    assert(ns1_wake_session_begin(&s, &a, UINT32_MAX - 100u, 500));
    assert(!ns1_wake_session_expire(&s, 200, 7));
    assert(ns1_wake_session_expire(&s, 399, 7));
    assert(s.state == NS1_SESSION_STOP_REQUIRED);
    ns1_wake_session_radio_stopped(&s, false);
    assert(s.state == NS1_SESSION_RESET_REQUIRED);
    assert(!ns1_wake_session_rearm(&s, true));

    s = (ns1_wake_session_t){0};
    assert(ns1_wake_session_begin(&s, &a, 100, 500));
    assert(ns1_wake_session_expire(&s, 101, 8)); // host changed mid-attempt
    ns1_wake_session_radio_stopped(&s, true);
    ns1_wake_session_bridge_started(&s, false);
    assert(s.state == NS1_SESSION_RESET_REQUIRED);
    assert(!ns1_wake_session_rearm(&s, true));

    s = (ns1_wake_session_t){0};
    assert(ns1_wake_session_begin(&s, &a, 100, 500));
    uint8_t reply[17] = {5};
    memcpy(reply + 1, a.selected_host, 6);
    assert(ns1_wake_session_phase2(&s, reply, sizeof(reply), 101, 101000, 100, 7));
    uint8_t out[12] = {0};
    ns1_phase3_timing_t timing = {0};
    assert(!ns1_wake_session_phase3(&s, out, &timing, 600, 600000, 7));
    assert(s.state == NS1_SESSION_STOP_REQUIRED);

    s = (ns1_wake_session_t){0};
    assert(ns1_wake_session_begin(&s, &a, 100, 500));
    assert(ns1_wake_session_phase2(&s, reply, sizeof(reply), 101, 101000, 100, 7));
    assert(!ns1_wake_session_phase3(&s, out, &timing, 101, 101635, 7));
    assert(s.state == NS1_SESSION_STOP_REQUIRED);

    s = (ns1_wake_session_t){0};
    assert(ns1_wake_session_begin(&s, &a, 100, 500));
    assert(ns1_wake_session_phase2(&s, reply, sizeof(reply), 101,
                                   UINT32_MAX - 100u, 100, 7));
    assert(ns1_wake_session_phase3(&s, out, &timing, 101, 533, 7));
    assert(timing.phase3_tx_us == 533);

    s = (ns1_wake_session_t){0};
    assert(ns1_wake_session_begin(&s, &a, 100, 500));
    assert(ns1_wake_session_phase2(&s, reply, sizeof(reply), 101, 101000, 100, 7));
    assert(!ns1_wake_session_phase2(&s, reply, sizeof(reply), 102, 102000, 101, 8));
    assert(s.state == NS1_SESSION_STOP_REQUIRED);
}

int main(void)
{
    test_admission();
    test_handoff();
    test_fail_closed();
    puts("PASS isolated Switch 1 wake admission and bridge handoff policy");
    return 0;
}
