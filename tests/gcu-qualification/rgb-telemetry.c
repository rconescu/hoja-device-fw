#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include "rgb_telemetry.h"

int main(void)
{
    uint8_t reply[GCU_RGB_TELEMETRY_REPLY_SIZE];
    rgb_s frame[GCU_RGB_TELEMETRY_COUNT] = {0};
    gcu_rgb_telemetry_arm();
    gcu_rgb_telemetry_reply(reply);
    assert(reply[0] == 0xB9u && reply[1] == 1u && reply[2] == 0u && reply[3] == 12u);

    for (unsigned i = 0; i < GCU_RGB_TELEMETRY_COUNT; ++i)
        frame[i] = (rgb_s){.r = i + 1u, .g = i + 2u, .b = i + 3u};
    gcu_rgb_telemetry_publish(frame);
    gcu_rgb_telemetry_reply(reply);
    assert(reply[2] == 1u && reply[4] == 2u && reply[5] == 0u);
    assert(reply[6] == 1u && reply[7] == 2u && reply[8] == 3u);
    assert(reply[27] == 8u && reply[28] == 9u && reply[29] == 10u); // A, physical index 7
    assert(reply[39] == 12u && reply[40] == 13u && reply[41] == 14u);

    for (unsigned i = 1; i < 180u; ++i)
        gcu_rgb_telemetry_publish(frame);
    gcu_rgb_telemetry_arm();
    gcu_rgb_telemetry_reply(reply);
    assert(reply[2] == 0u); // expired frame never masquerades as current
    gcu_rgb_telemetry_publish(frame);
    gcu_rgb_telemetry_reply(reply);
    assert(reply[2] == 1u);
    puts("PASS opt-in GCU V1 LED frame snapshot, expiry and physical color order");
}
