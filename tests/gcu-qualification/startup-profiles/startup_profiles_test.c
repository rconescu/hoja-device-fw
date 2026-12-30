#include <assert.h>
#include <stdio.h>
#include "utilities/startup_profiles.h"

int main(void)
{
    startup_profiles_config_s config = {STARTUP_PROFILES_MAGIC, 0x0fu, 0xe4u};
    for (unsigned i = 0; i < 4u; ++i)
        assert(startup_profiles_pick(config, (uint8_t)(1u << i), true, false) == (int)i);
    assert(startup_profiles_pick(config, 1u, false, false) == -1);
    assert(startup_profiles_pick(config, 1u, true, true) == -1);
    assert(startup_profiles_pick(config, 3u, true, false) == -1);
    assert(startup_profiles_pick(config, 0u, true, false) == -1);
    assert(startup_profiles_pick(config, 0x10u, true, false) == -1);
    config.enabled = 0x05u;
    assert(startup_profiles_pick(config, 2u, true, false) == -1);
    config.enabled = 0x10u;
    assert(!startup_profiles_valid(config));
    config = (startup_profiles_config_s){0};
    assert(startup_profiles_pick(config, 1u, true, false) == -1);
    config = (startup_profiles_config_s){STARTUP_PROFILES_MAGIC_CAPTURE,
        (uint8_t)(STARTUP_PROFILES_CAPTURE_ENABLE | (2u << 5) | 1u), 3u};
    assert(startup_profiles_valid(config));
    assert(startup_profiles_pick(config, 0u, true, false) == 2);
    assert(startup_profiles_pick(config, 1u, true, false) == 3);
    assert(startup_profiles_pick(config, 0u, false, false) == -1);
    assert(startup_profiles_pick(config, 0u, true, true) == -1);
    assert(startup_profiles_pick(config, 3u, true, false) == -1);
    config.enabled &= (uint8_t)~STARTUP_PROFILES_CAPTURE_ENABLE;
    assert(!startup_profiles_valid(config));
    config.enabled = 0x80u;
    assert(!startup_profiles_valid(config));
    puts("PASS startup profile chord decoder");
    return 0;
}
