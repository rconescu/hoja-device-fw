#define GCU_GRIP_TRACE_HOST_TEST 1
#define HOJA_GCU_R4K_GRIP_VISUAL 1
#include "../../rp2040/gcu_1/grip_trace.c"

#include <assert.h>

static uint32_t now_us;
static uint8_t last_code;
static unsigned emissions;

uint32_t time_us_32(void) { return now_us; }
void gcu_grip_trace_visual_emit(uint8_t code)
{
    last_code = code;
    ++emissions;
}

int main(void)
{
    gcu_grip_trace_init();
    gcu_grip_trace_visual_task(0); // Manual shutdown has no link reason.
    assert(emissions == 0);

    now_us = 1000;
    gcu_grip_trace_note(GCU_GRIP_TRACE_HID_DISCONNECT, 0x16, 1);
    now_us += 10000;
    gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT, 0x13, 1);
    gcu_grip_trace_visual_task(now_us + 700000);
    assert(emissions == 0);
    gcu_grip_trace_visual_task(now_us + 750000);
    assert(emissions == 1 && last_code == 5); // Remote close beats local callback.
    gcu_grip_trace_visual_task(now_us + 1000000);
    assert(emissions == 1);
    gcu_grip_trace_visual_task(1000 + 8000000);
    assert(emissions == 1);

    now_us = 1000 + 8000001;
    gcu_grip_trace_note(GCU_GRIP_TRACE_HID_CHANNEL_CLOSE, 0, 2);
    gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT, 0x16, 2);
    gcu_grip_trace_visual_task(now_us + 750000);
    assert(emissions == 2 && last_code == 12); // Peer-first close and matching local ACL close.

    now_us += 8000001;
    gcu_grip_trace_note(GCU_GRIP_TRACE_HID_CONTROL, 5, 3);
    gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT, 0x16, 3);
    gcu_grip_trace_visual_task(now_us + 750000);
    assert(emissions == 3 && last_code == 7); // Virtual-cable-unplug.

    gcu_grip_trace_init();
    now_us = UINT32_MAX - 100000;
    gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT, 0x08, 4);
    gcu_grip_trace_visual_task(now_us + 750000);
    assert(emissions == 4 && last_code == 3); // Wrap-safe timeout.
    gcu_grip_trace_visual_task(now_us + 8000000);
    assert(emissions == 4);

    // A failed wake can precede the Bluetooth task by more than eight seconds.
    gcu_grip_trace_init();
    now_us = 100;
    gcu_grip_trace_note(GCU_GRIP_TRACE_WAKE_STAGE, GCU_WAKE_TRACE_NATIVE_BOND, 0);
    gcu_grip_trace_visual_task(now_us + 12000000);
    assert(emissions == 5 && last_code == 9);
    gcu_grip_trace_visual_task(now_us + 13000000);
    assert(emissions == 5);

    gcu_grip_trace_init();
    now_us = 200;
    gcu_grip_trace_note(GCU_GRIP_TRACE_WAKE_STAGE, GCU_WAKE_TRACE_ADV_STARTED, 0);
    gcu_grip_trace_visual_task(now_us + 12000000);
    assert(emissions == 5); // Yellow already marks enabled advertising.

    gcu_grip_trace_init();
    now_us = 300;
    gcu_grip_trace_note(GCU_GRIP_TRACE_WAKE_STAGE, GCU_WAKE_TRACE_ADV_ENABLE, 7);
    gcu_grip_trace_visual_task(now_us + 12000000);
    assert(emissions == 6 && last_code == 10);

    // A missed boot-mode selection gets a distinct cue even if Bluetooth
    // does not start until after the original eight-second display window.
    gcu_grip_trace_init();
    now_us = 400;
    gcu_grip_trace_note(GCU_GRIP_TRACE_WAKE_STAGE, GCU_WAKE_TRACE_MODE, 0);
    gcu_grip_trace_visual_task(now_us + 12000000);
    assert(emissions == 7 && last_code == 11);

    // A later GAP close is shown separately if purple was already displayed.
    gcu_grip_trace_init();
    now_us = 500;
    gcu_grip_trace_note(GCU_GRIP_TRACE_HID_CHANNEL_CLOSE, 0, 9);
    gcu_grip_trace_visual_task(now_us + 750000);
    assert(emissions == 8 && last_code == 6);
    now_us += 900000;
    gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT, 0x16, 9);
    gcu_grip_trace_visual_task(now_us + 1999999);
    assert(emissions == 8); // Do not overwrite the earlier one-shot blink.
    gcu_grip_trace_visual_task(now_us + 2000000);
    assert(emissions == 9 && last_code == 12);

    // A different ACL handle must not be described as the same closure.
    gcu_grip_trace_init();
    now_us = 600;
    gcu_grip_trace_note(GCU_GRIP_TRACE_HID_CHANNEL_CLOSE, 0, 9);
    gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT, 0x16, 10);
    gcu_grip_trace_visual_task(now_us + 750000);
    assert(emissions == 10 && last_code == 6);
    return 0;
}
