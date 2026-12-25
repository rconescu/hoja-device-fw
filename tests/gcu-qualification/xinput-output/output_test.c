#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cores/core_xinput_output.h"
#include "transport/transport.h"

static tp_evt_s events[2];
static unsigned event_count;

void transport_evt_cb(tp_evt_s event)
{
    assert(event_count < 2);
    events[event_count++] = event;
}

int main(void)
{
    const uint8_t rumble[] = {0x00, 0x08, 0x00, 0x40, 0x00};
    const uint8_t player[] = {0x01, 0x03, 0x07};
    _core_xinput_report_tunnel_cb(NULL, 5);
    for (uint16_t length = 0; length < sizeof(rumble); ++length) {
        uint8_t *short_packet = malloc(length ? length : 1);
        assert(short_packet);
        memcpy(short_packet, rumble, length);
        _core_xinput_report_tunnel_cb(short_packet, length);
        free(short_packet);
        assert(event_count == 0);
    }
    _core_xinput_report_tunnel_cb(rumble, sizeof(rumble));
    assert(event_count == 1 && events[0].evt == TP_EVT_ERMRUMBLE);
    assert(events[0].evt_ermrumble.left == 0x40 &&
           events[0].evt_ermrumble.right == 0 &&
           !events[0].evt_ermrumble.leftbrake &&
           events[0].evt_ermrumble.rightbrake);

    event_count = 0;
    for (uint16_t length = 0; length < sizeof(player); ++length) {
        uint8_t *short_packet = malloc(length ? length : 1);
        assert(short_packet);
        memcpy(short_packet, player, length);
        _core_xinput_report_tunnel_cb(short_packet, length);
        free(short_packet);
        assert(event_count == 0);
    }
    _core_xinput_report_tunnel_cb(player, sizeof(player));
    assert(event_count == 2 && events[0].evt == TP_EVT_CONNECTIONCHANGE &&
           events[0].evt_connectionchange.connection == TP_CONNECTION_CONNECTED);
    assert(events[1].evt == TP_EVT_PLAYERLED &&
           events[1].evt_playernumber.player_number == 2);

    event_count = 0;
    const uint8_t disconnected[] = {0x01, 0x03, 0x03};
    _core_xinput_report_tunnel_cb(disconnected, sizeof(disconnected));
    assert(event_count == 1 && events[0].evt == TP_EVT_CONNECTIONCHANGE &&
           events[0].evt_connectionchange.connection == TP_CONNECTION_DISCONNECTED);

    puts("PASS XInput output length guards and preserved events");
    return 0;
}
