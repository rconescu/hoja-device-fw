/* Exercise the opt-in Switch reconnect window using the production policy. */
#include <assert.h>
#include <stdio.h>
#include "utilities/switch_reconnect_grace.h"

int main(void)
{
    assert(!switch_reconnect_power_ok(false, true, 4200));
    assert(!switch_reconnect_power_ok(true, false, 4200));
    assert(!switch_reconnect_power_ok(true, true, 0));
    assert(!switch_reconnect_power_ok(true, true, 3450));
    assert(!switch_reconnect_power_ok(true, true, 3634));
    assert(switch_reconnect_power_ok(true, true, 3635));
    assert(switch_reconnect_power_ok(true, true, 4400));
    assert(!switch_reconnect_power_ok(true, true, 4401));

    uint32_t start = UINT32_MAX - 100u;
    assert(switch_reconnect_action(start, start, false, true) == SWITCH_RECONNECT_WAIT);
    assert(switch_reconnect_action(start + 1u, start, false, false) == SWITCH_RECONNECT_SHUTDOWN);
    assert(switch_reconnect_action(start + SWITCH_RECONNECT_GRACE_US - 1u, start, false, true) ==
           SWITCH_RECONNECT_WAIT);
    assert(switch_reconnect_action(start + SWITCH_RECONNECT_GRACE_US, start, false, true) ==
           SWITCH_RECONNECT_SHUTDOWN);
    assert(switch_reconnect_action(start + SWITCH_RECONNECT_GRACE_US, start, true, true) ==
           SWITCH_RECONNECT_HANDOFF);
    puts("PASS Switch reconnect reserve, stale telemetry, configuration takeover and bounded timeout");
}
