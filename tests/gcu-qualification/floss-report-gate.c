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
static floss_err_t send_result = FLOSS_OK;
static profiles_host_handoff_state_t handoff_state = PROFILES_HOST_HANDOFF_READY;

profiles_host_handoff_state_t profiles_host_handoff_state(void) { return handoff_state; }
bool floss_hid_can_send_now(void) { return true; }
static void _bt_hal_shutdown(void) { ++shutdowns; }
static uint32_t _bt_hal_now_ms(void) { return 0; }
static void tasks_mark_sent_isr(void) { ++marked; }
static bool core_get_generated_report(core_report_s *out)
{
    ++generated;
    out->size = 2;
    out->data[0] = 0x30;
    out->data[1] = (uint8_t)generated;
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

    _send_pending = true;
    send_result = FLOSS_ERR_BUSY;
    _bt_hal_try_send();
    assert(_send_pending && generated == 2 && sent == 2 && marked == 1);
    send_result = FLOSS_OK;
    _bt_hal_try_send();
    assert(!_send_pending && generated == 3 && sent == 3 && marked == 2);
    assert(last_payload == 3); // Regenerated after congestion, never queued stale input.
    puts("production report handoff gate and freshness passed");
    return 0;
}
