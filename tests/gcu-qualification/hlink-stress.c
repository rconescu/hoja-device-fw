/* Both processors build this HLINK implementation. Simulate paced I2C exchanges. */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "drivers/bluetooth/hlink.h"

enum { COUNT = 10000 };
typedef struct {
    unsigned next;
    unsigned refuse_until;
    unsigned restarts;
    unsigned duration[COUNT];
    unsigned queued_at[COUNT];
} receiver_s;

static unsigned tick;

static bool receive(void *context, uint8_t channel, const uint8_t *bytes, uint16_t size)
{
    receiver_s *receiver = context;
    if (channel == HLINK_CH_IDLE)
    {
        ++receiver->restarts;
        return true;
    }
    assert(channel == HLINK_CH_HCI_ACL && size >= 4);
    if (tick < receiver->refuse_until) return false;
    unsigned id = bytes[0] | bytes[1] << 8;
    assert(id == receiver->next && id < COUNT);
    for (unsigned i = 2; i < size; i++)
        assert(bytes[i] == (uint8_t)(id ^ i));
    receiver->duration[id] = tick - receiver->queued_at[id] + 1;
    ++receiver->next;
    return true;
}

static void transfer(hlink_s *host, hlink_s *bridge, bool impair)
{
    uint8_t frame[HLINK_FRAME_SIZE];
    hlink_build(host, frame);
    if (!impair || tick % 73 != 17)
    {
        if (impair && tick % 97 == 36)
        {
            frame[13] ^= 0x08;
            assert(!hlink_receive(bridge, frame));
        }
        else assert(hlink_receive(bridge, frame));
    }
    hlink_build(bridge, frame);
    if (!impair || tick % 41 != 9)
        assert(hlink_receive(host, frame));
}

static int ascending(const void *a, const void *b)
{
    return (*(const unsigned *)a > *(const unsigned *)b) - (*(const unsigned *)a < *(const unsigned *)b);
}

static void run(bool impair)
{
    hlink_s host, bridge;
    receiver_s incoming = {0};
    uint8_t host_queue[4096], bridge_queue[4096];
    hlink_init(&host, host_queue, sizeof(host_queue), 27, NULL, NULL);
    hlink_init(&bridge, bridge_queue, sizeof(bridge_queue), 44, receive, &incoming);
    unsigned queued = 0, backpressure = 0;
    for (tick = 0; incoming.next < COUNT && tick < 200000; ++tick)
    {
        if (queued < COUNT)
        {
            unsigned size = 4 + (queued * 31u % 382u);
            uint8_t data[385] = {queued & 255u, queued >> 8};
            for (unsigned i = 2; i < size; i++) data[i] = (uint8_t)(queued ^ i);
            if (hlink_send(&host, HLINK_CH_HCI_ACL, data, size))
                incoming.queued_at[queued++] = tick;
            else ++backpressure;
        }
        if (impair && tick % 1019 == 17) incoming.refuse_until = tick + 9;
        transfer(&host, &bridge, impair);
    }
    assert(incoming.next == COUNT);
    assert(backpressure > 0);
    if (impair)
        assert(bridge.stats.crc_errors && bridge.stats.refused && host.stats.retransmits);
    qsort(incoming.duration, COUNT, sizeof(unsigned), ascending);
    printf("%s frames=%u rejected_enqueue=%u crc_errors=%u retries=%u "
           "delivery_in_exchanges_min_p50_p95_p99_max=%u/%u/%u/%u/%u\n",
           impair ? "faults" : "clean", tick, backpressure, bridge.stats.crc_errors, host.stats.retransmits,
           incoming.duration[0], incoming.duration[COUNT / 2], incoming.duration[COUNT * 95 / 100],
           incoming.duration[COUNT * 99 / 100], incoming.duration[COUNT - 1]);

    unsigned resets = incoming.restarts;
    hlink_init(&host, host_queue, sizeof(host_queue), 29, NULL, NULL);
    for (unsigned i = 0; i < 16; ++i) transfer(&host, &bridge, false);
    assert(incoming.restarts == resets + 1);
    puts("PASS new peer session recognized");
}

int main(void)
{
    run(false);
    run(true);
}
