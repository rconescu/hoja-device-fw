#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "secure_channel.h"

static unsigned calls;
static bool accept_packet;

static bool process_packet(const uint8_t *packet, size_t length, void *user)
{
    assert(packet && user == &calls && length > 0 && length <= GCU_SECURE_WEBUSB_MAX);
    ++calls;
    return accept_packet;
}

static void frame(uint8_t *out, uint64_t nonce, uint32_t sequence,
                  uint8_t operation, size_t length)
{
    memset(out, 0xa5, GCU_SECURE_FRAME_MAX);
    out[0] = GCU_SECURE_WIRE_VERSION;
    out[1] = operation;
    for (unsigned i = 0; i < 8; ++i)
        out[2 + i] = (uint8_t)(nonce >> (8 * i));
    for (unsigned i = 0; i < 4; ++i)
        out[10 + i] = (uint8_t)(sequence >> (8 * i));
    assert(length <= GCU_SECURE_WEBUSB_MAX);
}

static gcu_secure_result_t write_frame(gcu_secure_channel_t *c, uint16_t handle,
                                      uint64_t epoch, uint8_t level, uint64_t now,
                                      const uint8_t *bytes, size_t length,
                                      bool gameplay, bool legacy)
{
    return gcu_secure_channel_write(c, handle, epoch, level, now, gameplay, legacy,
                                    bytes, length, process_packet,
                                    &calls);
}

int main(void)
{
    uint8_t bytes[GCU_SECURE_FRAME_MAX];
    gcu_secure_channel_t c = {0};
    const uint64_t nonce = UINT64_C(0x9d652d1af074c381);
    assert(!gcu_secure_channel_open(&c, 4, 1, 0, 100, false, false));
    assert(!gcu_secure_channel_open(&c, 4, 1, nonce, 100, true, false));
    assert(gcu_secure_channel_open(&c, 4, 1, nonce, 100, false, false));
    assert(!gcu_secure_channel_open(&c, 4, 2, nonce, 101, false, false));
    frame(bytes, nonce, 1, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 1, 4, 101, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_DENIED);
    assert(!c.session.active);
    assert(gcu_secure_channel_open(&c, 4, 1, nonce, 100, false, false));
    gcu_secure_channel_security(&c, 4, 1, 4);
    assert(write_frame(&c, 5, 1, 4, 102, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_DENIED);
    assert(write_frame(&c, 4, 2, 4, 102, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_DENIED);
    assert(write_frame(&c, 4, 1, 4, 103, bytes, GCU_SECURE_FRAME_HEADER - 1,
                       false, false) == GCU_SECURE_MALFORMED);
    assert(c.session.last_activity_us == 100);
    bytes[0] = 2;
    assert(write_frame(&c, 4, 1, 4, 104, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_MALFORMED);
    bytes[0] = 1;
    frame(bytes, nonce ^ 1, 1, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 1, 4, 105, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_REPLAY);
    frame(bytes, nonce, 2, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 1, 4, 106, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_REPLAY);
    assert(c.session.last_activity_us == 100);
    frame(bytes, nonce, 1, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 1, 4, 107, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_ACCEPTED);
    assert(c.next_sequence == 2 && c.session.last_activity_us == 107);
    assert(write_frame(&c, 4, 1, 4, 108, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_REPLAY);
    frame(bytes, nonce, 2, GCU_SECURE_OP_WEBUSB, 1);
    assert(write_frame(&c, 4, 1, 4, 109, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_MALFORMED);
    assert(gcu_secure_channel_write(&c, 4, 1, 4, 109, false, false, bytes,
                                    GCU_SECURE_FRAME_HEADER + 1, NULL, &calls) ==
           GCU_SECURE_MALFORMED);
    assert(c.next_sequence == 2);
    accept_packet = false;
    assert(write_frame(&c, 4, 1, 4, 110, bytes, GCU_SECURE_FRAME_HEADER + 1,
                       false, false) == GCU_SECURE_HANDLER_FAILED);
    assert(calls == 1 && c.next_sequence == 3);
    assert(write_frame(&c, 4, 1, 4, 111, bytes, GCU_SECURE_FRAME_HEADER + 1,
                       false, false) == GCU_SECURE_REPLAY);
    frame(bytes, nonce, 3, GCU_SECURE_OP_WEBUSB, GCU_SECURE_WEBUSB_MAX);
    accept_packet = true;
    assert(write_frame(&c, 4, 1, 4, 112, bytes, GCU_SECURE_FRAME_MAX,
                       false, false) == GCU_SECURE_ACCEPTED);
    assert(calls == 2);
    assert(write_frame(&c, 4, 1, 4, 113, bytes, GCU_SECURE_FRAME_MAX + 1,
                       false, false) == GCU_SECURE_MALFORMED);
    frame(bytes, nonce, 4, GCU_SECURE_OP_ACK, 4);
    assert(write_frame(&c, 4, 1, 4, 114, bytes, GCU_SECURE_FRAME_HEADER + 3,
                       false, false) == GCU_SECURE_MALFORMED);
    assert(c.next_sequence == 4);
    assert(write_frame(&c, 4, 1, 4, 114, bytes, GCU_SECURE_FRAME_HEADER + 4,
                       false, false) == GCU_SECURE_ACCEPTED);
    assert(c.next_sequence == 5 && calls == 2);
    frame(bytes, nonce, 5, GCU_SECURE_OP_STATUS, 0);
    assert(write_frame(&c, 4, 1, 4, 114, bytes, GCU_SECURE_FRAME_HEADER + 1,
                       false, false) == GCU_SECURE_MALFORMED);
    assert(write_frame(&c, 4, 1, 4, 114, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_ACCEPTED);
    assert(c.next_sequence == 6 && calls == 2);
    frame(bytes, nonce, 6, GCU_SECURE_OP_CONFIG_CHUNK, 2);
    assert(write_frame(&c, 4, 1, 4, 114, bytes, GCU_SECURE_FRAME_HEADER + 1,
                       false, false) == GCU_SECURE_MALFORMED);
    assert(write_frame(&c, 4, 1, 4, 114, bytes, GCU_SECURE_FRAME_HEADER + 2,
                       false, false) == GCU_SECURE_ACCEPTED);
    assert(c.next_sequence == 7 && calls == 2);
    frame(bytes, nonce, 7, 99, 0);
    assert(write_frame(&c, 4, 1, 4, 114, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_MALFORMED);
    frame(bytes, nonce, 7, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 1, 4, 115, bytes, GCU_SECURE_FRAME_HEADER,
                       true, false) == GCU_SECURE_DENIED);
    assert(!c.session.active);

    assert(gcu_secure_channel_open(&c, 4, 3, nonce + 1, 200, false, false));
    gcu_secure_channel_security(&c, 4, 3, 4);
    frame(bytes, nonce, 1, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 3, 4, 201, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_REPLAY);
    frame(bytes, nonce + 1, 1, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 3, 3, 202, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_DENIED);
    assert(!c.session.active);
    assert(gcu_secure_channel_open(&c, 4, 4, nonce + 2, 300, false, false));
    gcu_secure_channel_security(&c, 4, 4, 4);
    frame(bytes, nonce + 2, 1, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 4, 4, 299, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_DENIED);
    assert(!c.session.active);
    assert(gcu_secure_channel_open(&c, 4, 5, nonce + 3, 400, false, false));
    gcu_secure_channel_security(&c, 4, 5, 4);
    frame(bytes, nonce + 3, 1, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 5, 4, 400 + GCU_SECURE_SESSION_US, bytes,
                       GCU_SECURE_FRAME_HEADER, false, false) == GCU_SECURE_DENIED);
    assert(!c.session.active);

    assert(gcu_secure_channel_open(&c, 4, 6, nonce + 4, 500, false, false));
    gcu_secure_channel_security(&c, 4, 6, 4);
    gcu_secure_channel_disconnected(&c, 4, 7);
    assert(c.session.active);
    gcu_secure_channel_disconnected(&c, 4, 6);
    assert(!c.session.active && !c.nonce);
    assert(gcu_secure_channel_open(&c, 4, 7, nonce + 5, 600, false, false));
    gcu_secure_channel_security(&c, 4, 7, 4);
    gcu_secure_channel_tick(&c, 600 + GCU_SECURE_SESSION_US, false, false);
    assert(!c.session.active && !c.nonce);
    assert(gcu_secure_channel_open(&c, 4, 8, nonce + 6, 700, false, false));
    gcu_secure_channel_security(&c, 4, 8, 4);
    c.next_sequence = UINT32_MAX;
    frame(bytes, nonce + 6, UINT32_MAX, GCU_SECURE_OP_PING, 0);
    assert(write_frame(&c, 4, 8, 4, 701, bytes, GCU_SECURE_FRAME_HEADER,
                       false, false) == GCU_SECURE_REPLAY);
    gcu_secure_channel_close(&c);
    assert(!c.session.active && !c.nonce && !c.next_sequence);
    return 0;
}
