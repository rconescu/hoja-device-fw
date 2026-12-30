#include <assert.h>
#include <stddef.h>
#include <string.h>

#include "input/idle_policy.h"
#include "settings_shared_types.h"
#include "utilities/static_config.h"

_Static_assert(offsetof(gamepadConfig_s, reserved) == 53, "GID1 offset changed");
_Static_assert(sizeof(((gamepadConfig_s *)0)->reserved) == 11, "GID1 size changed");
_Static_assert(offsetof(deviceInfoStatic_s, reserved_bytes) == 709, "public capability offset changed");

int main(void)
{
    uint8_t blank[11] = {0};
    assert(idle_policy_seconds(blank) == 300);
    idle_policy_bootstrap(blank);
    assert(memcmp(blank, "GID1", 4) == 0);
    assert(idle_policy_seconds(blank) == 300);
    blank[4] = 60; blank[5] = 0;
    blank[6] = (60u ^ 0xFFFFu) & 0xFFu;
    blank[7] = (60u ^ 0xFFFFu) >> 8;
    assert(idle_policy_seconds(blank) == 60);
    blank[6] ^= 1;
    assert(idle_policy_seconds(blank) == 300);
    uint8_t erased[11];
    memset(erased, 0xFF, sizeof erased);
    idle_policy_bootstrap(erased);
    assert(idle_policy_seconds(erased) == 300);
    erased[4] = 0x58; erased[5] = 0x02; // 600 seconds
    erased[6] = (600u ^ 0xFFFFu) & 0xFFu;
    erased[7] = (600u ^ 0xFFFFu) >> 8;
    assert(idle_policy_seconds(erased) == 600);
    erased[4] = 0x59; // 601 seconds is outside the range
    assert(idle_policy_seconds(erased) == 300);
    uint8_t foreign[11];
    memset(foreign, 0xA5, sizeof foreign);
    idle_policy_bootstrap(foreign);
    for (unsigned i = 0; i < sizeof foreign; ++i) assert(foreign[i] == 0xA5);
    return 0;
}
