#define GCU_GRIP_TRACE_HOST_TEST 1
#define HOJA_GCU_R4K_GRIP_VISUAL 1
#include "../../rp2040/gcu_1/grip_trace.c"

#include <stdatomic.h>
#include <stdio.h>

enum { WRITERS = 2, NOTES_PER_WRITER = 10000 };
static atomic_uint clock_us;
static atomic_uint visual_emissions;
uint32_t time_us_32(void) { return atomic_fetch_add(&clock_us, 1u) + 1u; }
void gcu_grip_trace_visual_emit(uint8_t code)
{
    assert(code > 0 && code <= 7);
    atomic_fetch_add(&visual_emissions, 1u);
}

static void *writer(void *argument)
{
    const uintptr_t writer_id = (uintptr_t)argument;
    for (unsigned i = 0; i < NOTES_PER_WRITER; ++i)
        gcu_grip_trace_note(GCU_GRIP_TRACE_GAP_DISCONNECT,
                            (uint8_t)(writer_id + 1), (uint16_t)i);
    return NULL;
}

static void *reader(void *argument)
{
    (void)argument;
    uint8_t packet[64];
    for (unsigned i = 0; i < NOTES_PER_WRITER; ++i) {
        (void)gcu_grip_trace_visual_task(atomic_load(&clock_us) + 750000u);
        assert(gcu_grip_trace_page(i % 3, packet));
        assert(packet[0] == 0xB8 && packet[1] == 1 && packet[2] == i % 3);
        assert(packet[3] <= 7);
        for (unsigned j = 0; j < packet[3]; ++j) {
            const uint8_t *event = &packet[8 + j * 8];
            assert(event[4] == GCU_GRIP_TRACE_BOOT ||
                   event[4] == GCU_GRIP_TRACE_GAP_DISCONNECT);
        }
    }
    return NULL;
}

int main(void)
{
    gcu_grip_trace_init();
    pthread_t writers[WRITERS], scanning;
    for (uintptr_t i = 0; i < WRITERS; ++i)
        assert(!pthread_create(&writers[i], NULL, writer, (void *)i));
    assert(!pthread_create(&scanning, NULL, reader, NULL));
    for (unsigned i = 0; i < WRITERS; ++i)
        assert(!pthread_join(writers[i], NULL));
    assert(!pthread_join(scanning, NULL));
    uint8_t packet[64];
    assert(gcu_grip_trace_page(0, packet));
    const uint32_t next = (uint32_t)packet[4] | (uint32_t)packet[5] << 8 |
                          (uint32_t)packet[6] << 16 | (uint32_t)packet[7] << 24;
    assert(next == 1u + WRITERS * NOTES_PER_WRITER);
    puts("grip trace concurrent writers/readers: pass");
}
