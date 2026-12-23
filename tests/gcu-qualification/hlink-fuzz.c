/* Defensive HLINK parser fuzzing initialized with an ordinary peer session. */
#include <assert.h>
#include <string.h>
#include "drivers/bluetooth/hlink.h"

static bool consume(void *context, uint8_t channel, const uint8_t *data, uint16_t len)
{
    assert(len <= HLINK_PACKET_MAX);
    if (channel && len) *(uint8_t *)context ^= data[len - 1];
    return (*(uint8_t *)context & 3u) != 3u;
}

static void stamp(uint8_t frame[HLINK_FRAME_SIZE])
{
    uint16_t crc = hlink_crc16(frame, 30);
    frame[30] = crc >> 8;
    frame[31] = crc & 0xff;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    uint8_t queue[2048], result = 0;
    hlink_s link;
    hlink_init(&link, queue, sizeof(queue), 1, consume, &result);
    uint8_t frame[HLINK_FRAME_SIZE] = {0};
    frame[28] = 1;
    frame[29] = 2;
    stamp(frame);
    hlink_receive(&link, frame);
    hlink_receive(&link, frame);
    for (; size >= HLINK_FRAME_SIZE; size -= HLINK_FRAME_SIZE, data += HLINK_FRAME_SIZE)
    {
        memcpy(frame, data, sizeof(frame));
        if (frame[30] & 1)
        {
            frame[28] = link.session;
            if (frame[30] & 2) frame[29] = link.peer_session;
            if (frame[30] & 4) frame[0] = (frame[0] & 0xf0) | link.rx_expected;
            stamp(frame);
        }
        hlink_receive(&link, frame);
        hlink_send(&link, HLINK_CH_CTRL, data, data[0] % sizeof(frame));
        hlink_build(&link, frame);
        assert(link.txq_used <= sizeof(queue) && link.rx_len <= HLINK_PACKET_MAX);
    }
    return 0;
}
