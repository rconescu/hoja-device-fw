#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "devices/animations/rgb_rules.h"
#include "hal/record_hal.h"

static uint8_t stored[RECORD_HAL_PAYLOAD_MAX_LEN];
static uint32_t stored_len;
static unsigned writes;
static bool fail_write;

const uint8_t *record_hal_find(uint16_t id, uint32_t *size)
{
    assert(id == RECORD_HAL_ID_RGB_RULES);
    if (size) *size = stored_len;
    return stored_len ? stored : NULL;
}

bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    assert(id == RECORD_HAL_ID_RGB_RULES && count == 1 && parts[0].len <= sizeof(stored));
    ++writes;
    if (fail_write) return false;
    memcpy(stored, parts[0].data, parts[0].len);
    stored_len = parts[0].len;
    return true;
}

int main(void)
{
    assert(RECORD_HAL_ID_CONSOLE_HOSTS == 5 && RECORD_HAL_ID_NS2_PAIRING == 6 &&
           RECORD_HAL_ID_RADIO == 7 && RECORD_HAL_ID_RGB_RULES == 8);
    rgb_rules_init();
    assert(!rgb_rules_any_active());
    rgb_rules_s unchanged = {.count = 99};
    assert(!rgb_rules_load(&unchanged) && unchanged.count == 99);
    rgb_rules_s rules = {.count = 6};
    rules.rules[0] = (rgb_rule_s){.when_all = RGB_RULE_CONTEXT_CONNECTED,
                                .rgb = 0x102030, .group = RGB_RULE_ALL_GROUPS,
                                .priority = 1, .profile_mask = 1};
    rules.rules[1] = (rgb_rule_s){.when_all = RGB_RULE_CONTEXT_CHARGING,
                                .when_none = RGB_RULE_CONTEXT_FAULT,
                                .rgb = 0x405060, .group = 2,
                                .priority = 3, .profile_mask = 1};
    rules.rules[2] = (rgb_rule_s){.when_all = RGB_RULE_CONTEXT_CHARGING,
                                .rgb = 0x708090, .group = 2,
                                .priority = 3, .profile_mask = 1};
    rules.rules[3] = (rgb_rule_s){.when_all = RGB_RULE_CONTEXT_PAIRING,
                                .rgb = 0x112233, .group = 3,
                                .priority = 4, .profile_mask = 1};
    rules.rules[4] = (rgb_rule_s){.when_all = RGB_RULE_CONTEXT_UPDATE,
                                .rgb = 0x223344, .group = 4,
                                .priority = 4, .profile_mask = 1};
    rules.rules[5] = (rgb_rule_s){.when_all = RGB_RULE_CONTEXT_SWITCH_2,
                                .rgb = 0x334455, .group = 5,
                                .priority = 4, .profile_mask = 1};
    assert(rgb_rules_save(&rules) && writes == 1);
    assert(rgb_rules_save(&rules) && writes == 1); // No unchanged flash write.
    uint32_t rgb = 0;
    assert(rgb_rules_pick(&rules, RGB_RULE_CONTEXT_CHARGING, 0, 2, &rgb) && rgb == 0x405060);
    assert(rgb_rules_pick(&rules, RGB_RULE_CONTEXT_CONNECTED, 0, 2, &rgb) && rgb == 0x102030);
    assert(rgb_rules_pick(&rules, RGB_RULE_CONTEXT_CHARGING | RGB_RULE_CONTEXT_FAULT, 0, 2, &rgb) &&
           rgb == 0x708090);
    assert(!rgb_rules_pick(&rules, RGB_RULE_CONTEXT_CHARGING, 1, 2, &rgb));
    assert(!rgb_rules_pick(&rules, RGB_RULE_CONTEXT_CHARGING, 0, 32, &rgb));
    assert(rgb_rules_active_color(RGB_RULE_CONTEXT_CHARGING, 0, 2, &rgb) && rgb == 0x405060);
    assert(!rgb_rules_active_color(0, 0, 3, &rgb));
    rgb_rules_set_pairing_active(true);
    assert(rgb_rules_active_color(0, 0, 3, &rgb) && rgb == 0x112233);
    rgb_rules_set_pairing_active(false);
    assert(!rgb_rules_active_color(0, 0, 3, &rgb));
    rgb_rules_set_update_active(true);
    assert(rgb_rules_active_color(0, 0, 4, &rgb) && rgb == 0x223344);
    rgb_rules_set_update_active(false);
    assert(!rgb_rules_active_color(0, 0, 4, &rgb));
    rgb_rules_set_console_type(CONSOLE_TYPE_SWITCH_2);
    assert(rgb_rules_active_color(0, 0, 5, &rgb) && rgb == 0x334455);
    rgb_rules_set_console_type(CONSOLE_TYPE_SWITCH_1);
    assert(!rgb_rules_active_color(0, 0, 5, &rgb));
    rgb_rules_set_console_type(CONSOLE_TYPE_UNKNOWN);
    assert(!rgb_rules_active_color(0, 0, 5, &rgb));
    rgb_rules_set_context(RGB_RULE_CONTEXT_FAULT | (1u << 31));
    assert(rgb_rules_get_context() == RGB_RULE_CONTEXT_FAULT);
    assert(rgb_rules_active_color(RGB_RULE_CONTEXT_CHARGING, 0, 2, &rgb) && rgb == 0x708090);
    rgb_rules_init();
    assert(rgb_rules_any_active() && rgb_rules_get_context() == 0);
    assert(!rgb_rules_active_color(0, 0, 3, &rgb));
    rgb_rules_s loaded = {0};
    assert(rgb_rules_load(&loaded) && loaded.count == 6);

    rules.rules[0].when_none = RGB_RULE_CONTEXT_CONNECTED;
    assert(!rgb_rules_save(&rules));
    rules.rules[0].when_none = 0;
    rules.rules[0].profile_mask = 0;
    assert(!rgb_rules_save(&rules));
    rules.rules[0].profile_mask = 1;
    rules.rules[0].rgb = 0x1000000;
    assert(!rgb_rules_save(&rules));
    rules.rules[0].rgb = 0x102030;
    rules.rules[0].priority = 2;
    fail_write = true;
    assert(!rgb_rules_save(&rules));
    fail_write = false;
    assert(rgb_rules_load(&loaded) && loaded.rules[0].priority == 1);

    stored[4] = 2; // Future version: preserve bytes, disable rules on init.
    assert(!rgb_rules_load(&unchanged) && unchanged.count == 99);
    rgb_rules_init();
    assert(!rgb_rules_any_active());
    stored[4] = 1;
    --stored_len;
    assert(!rgb_rules_load(&unchanged) && unchanged.count == 99);
    puts("PASS versioned RGB rule persistence and selection");
    return 0;
}
