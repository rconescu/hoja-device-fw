// Compile the actual RP2040 Bluetooth report producer with observable app and
// radio shims. No report body or handoff decision is reimplemented here.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "floss/floss.h"
#include "utilities/profiles.h"

#define HOJA_GCU_R4K_HOST_PROFILE 1
#define HOJA_BT_FLOSS_DIAG 0
typedef struct { uint8_t size; uint8_t data[64]; } core_report_s;
static bool _send_pending, _connected;
static uint32_t _wii_last_report_ms;
static unsigned generated, sent, marked, shutdowns;
static uint8_t last_payload;
static uint8_t physical_input;
static bool use_physical_input;
static floss_err_t send_result = FLOSS_OK;
static bool can_send = true;
static uint32_t now_ms = 100;
static profiles_host_handoff_state_t handoff_state = PROFILES_HOST_HANDOFF_READY;

profiles_host_handoff_state_t profiles_host_handoff_state(void) { return handoff_state; }
bool floss_hid_can_send_now(void) { return can_send; }
static void _bt_hal_shutdown(void) { ++shutdowns; }
static uint32_t _bt_hal_now_ms(void) { return now_ms; }
static void tasks_mark_sent_isr(void) { ++marked; }
static bool core_get_generated_report(core_report_s *out)
{
    ++generated;
    out->size = 2;
    out->data[0] = 0x30;
    out->data[1] = use_physical_input ? physical_input : (uint8_t)generated;
    return true;
}
floss_err_t floss_hid_send_input_now(uint8_t id, const uint8_t *data, uint16_t len)
{
    assert(id == 0x30 && len == 1);
    last_payload = data[0];
    ++sent;
    return send_result;
}

#include "generated-floss-report-gate.inc"

int main(void)
{
    _connected = _send_pending = true;
    handoff_state = PROFILES_HOST_HANDOFF_PENDING;
    _bt_hal_try_send();
    assert(_send_pending && generated == 0 && sent == 0 && shutdowns == 0);

    handoff_state = PROFILES_HOST_HANDOFF_FAILED;
    _bt_hal_try_send();
    assert(!_send_pending && generated == 0 && sent == 0 && shutdowns == 1);

    _send_pending = true;
    handoff_state = PROFILES_HOST_HANDOFF_READY;
    _bt_hal_try_send();
    assert(!_send_pending && generated == 1 && sent == 1 && marked == 1);
    assert(last_payload == 1);
    assert(_wii_last_report_ms == 100);

    _send_pending = true;
    send_result = FLOSS_ERR_BUSY;
    now_ms = 200;
    _bt_hal_try_send();
    assert(_send_pending && generated == 2 && sent == 2 && marked == 1);
    assert(_wii_last_report_ms == 100);
    send_result = FLOSS_OK;
    now_ms = 300;
    _bt_hal_try_send();
    assert(!_send_pending && generated == 3 && sent == 3 && marked == 2);
    assert(last_payload == 3); // Regenerated after congestion, never queued stale input.
    assert(_wii_last_report_ms == 300);

    _send_pending = true;
    can_send = false;
    now_ms = 400;
    _bt_hal_try_send();
    assert(_send_pending && generated == 3 && sent == 3 && marked == 2);
    assert(_wii_last_report_ms == 300);

    can_send = true;
    send_result = FLOSS_ERR_STATE;
    now_ms = 500;
    _bt_hal_try_send();
    assert(!_send_pending && generated == 4 && sent == 4 && marked == 2);
    assert(_wii_last_report_ms == 300);

    // A pending retry must not leak the old host's mapping after handoff fails.
    send_result = FLOSS_ERR_BUSY;
    _send_pending = true;
    _bt_hal_try_send();
    assert(_send_pending && generated == 5 && sent == 5 && marked == 2);
    handoff_state = PROFILES_HOST_HANDOFF_FAILED;
    _bt_hal_try_send();
    assert(!_send_pending && generated == 5 && sent == 5 && shutdowns == 2);

    // Repeated radio pool congestion must never deliver a previous input.
    // This runs the extracted production report producer, not a rewritten
    // scheduling model. The physical input changes even on deferred ticks.
    handoff_state = PROFILES_HOST_HANDOFF_READY;
    use_physical_input = true;
    unsigned successful = 0, deferred = 0;
    for (unsigned tick = 0; tick < 8192; ++tick)
    {
        physical_input = (uint8_t)(tick * 73u + 19u);
        now_ms = 1000u + tick;
        can_send = tick % 13u != 0u;
        send_result = tick % 7u == 0u ? FLOSS_ERR_BUSY : FLOSS_OK;
        _send_pending = true;
        unsigned before = marked;
        _bt_hal_try_send();
        if (!can_send || send_result == FLOSS_ERR_BUSY)
        {
            assert(_send_pending && marked == before);
            ++deferred;
        }
        else
        {
            assert(!_send_pending && marked == before + 1);
            assert(last_payload == physical_input);
            assert(_wii_last_report_ms == now_ms);
            ++successful;
        }
    }
    assert(successful > 0 && deferred > 0);
    can_send = true;
    send_result = FLOSS_ERR_BUSY;
    _send_pending = true;
    _bt_hal_try_send();
    assert(_send_pending);
    send_result = FLOSS_OK;
    physical_input = 0xEE;
    ++now_ms;
    _bt_hal_try_send();
    assert(!_send_pending && last_payload == physical_input);
    assert(_wii_last_report_ms == now_ms);
    puts("production report handoff gate and freshness passed");
    return 0;
}
