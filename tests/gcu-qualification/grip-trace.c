#define GCU_GRIP_TRACE_HOST_TEST 1
#include "../../rp2040/gcu_1/grip_trace.c"

#include <assert.h>
#include <stdio.h>

static uint32_t clock_us;
uint32_t time_us_32(void) { return ++clock_us; }

static uint32_t sequence(const uint8_t packet[64])
{
    return (uint32_t)packet[4] | (uint32_t)packet[5] << 8 |
           (uint32_t)packet[6] << 16 | (uint32_t)packet[7] << 24;
}

static void assert_entry(const uint8_t packet[64], unsigned at, uint32_t time,
                         uint8_t event, uint8_t detail, uint16_t handle)
{
    const uint8_t *row = &packet[8 + at * 8];
    uint32_t found_time = (uint32_t)row[0] | (uint32_t)row[1] << 8 |
                          (uint32_t)row[2] << 16 | (uint32_t)row[3] << 24;
    assert(found_time == time);
    assert(row[4] == event);
    assert(row[5] == detail);
    assert(((uint16_t)row[6] | (uint16_t)row[7] << 8) == handle);
}

int main(void)
{
    uint8_t page0[64], page1[64], page2[64];
    assert(!gcu_grip_trace_page(0, page0));
    gcu_grip_trace_init();
    assert(gcu_grip_trace_page(0, page0));
    assert(page0[0] == 0xB8 && page0[1] == 1 && page0[2] == 0);
    assert(page0[3] == 1 && sequence(page0) == 1);
    assert_entry(page0, 0, 1, GCU_GRIP_TRACE_BOOT, 0, 0);
    assert(!gcu_grip_trace_page(3, page0));

    for (unsigned i = 0; i < 20; ++i)
        gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT, (uint8_t)i,
                            (uint16_t)(0x100 + i));
    assert(gcu_grip_trace_page(0, page0));
    assert(gcu_grip_trace_page(1, page1));
    assert(gcu_grip_trace_page(2, page2));
    assert(sequence(page0) == 21 && sequence(page1) == 21 && sequence(page2) == 21);
    assert(page0[3] == 7 && page1[3] == 7 && page2[3] == 2);
    for (unsigned i = 0; i < 16; ++i) {
        const uint8_t *packet = i < 7 ? page0 : (i < 14 ? page1 : page2);
        unsigned local = i < 7 ? i : (i < 14 ? i - 7 : i - 14);
        assert_entry(packet, local, i + 6, GCU_GRIP_TRACE_GAP_DISCONNECT,
                     (uint8_t)(i + 4), (uint16_t)(0x104 + i));
    }

    // A software restart leaves the NOLOAD region, but reinitializes the lock.
    _ready = false;
    assert(!pthread_mutex_destroy(&_lock));
    gcu_grip_trace_init();
    assert(gcu_grip_trace_page(2, page2));
    assert(sequence(page2) == 22 && page2[3] == 2);
    assert_entry(page2, 1, 22, GCU_GRIP_TRACE_BOOT, 0, 0);

    // Cold or corrupt RAM is treated as empty and never exposed as a trace.
    _ready = false;
    assert(!pthread_mutex_destroy(&_lock));
    _keep.magic_inverse ^= 1;
    gcu_grip_trace_init();
    assert(gcu_grip_trace_page(0, page0));
    assert(sequence(page0) == 1 && page0[3] == 1);
    assert_entry(page0, 0, 23, GCU_GRIP_TRACE_BOOT, 0, 0);
    gcu_grip_trace_note(GCU_GRIP_TRACE_HID_CHANNEL_CLOSE, 0, 0x42);
    gcu_grip_trace_note(GCU_GRIP_TRACE_HID_CHANNEL_CLOSE, 3, 0x42);
    assert(gcu_grip_trace_page(0, page0));
    assert(sequence(page0) == 3 && page0[3] == 3);
    assert_entry(page0, 1, 24, GCU_GRIP_TRACE_HID_CHANNEL_CLOSE, 0, 0x42);
    assert_entry(page0, 2, 25, GCU_GRIP_TRACE_HID_CHANNEL_CLOSE, 3, 0x42);
    gcu_grip_trace_note(GCU_GRIP_TRACE_WAKE_STAGE, GCU_WAKE_TRACE_ADV_ENABLE, 0xffff);
    assert(gcu_grip_trace_page(0, page0));
    assert(sequence(page0) == 4 && page0[3] == 4);
    assert_entry(page0, 3, 26, GCU_GRIP_TRACE_WAKE_STAGE, GCU_WAKE_TRACE_ADV_ENABLE, 0xffff);
    puts("grip trace ring, pages, warm reset and corrupt RAM: pass");
}
