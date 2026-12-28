#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <pthread.h>
#include <stdatomic.h>

#include "devices/animations/rgb_rules.h"
#include "devices/animations/rgb_rules_config.h"
#include "hal/record_hal.h"
#include "usb/webusb.h"

static uint8_t stored[RECORD_HAL_PAYLOAD_MAX_LEN];
static uint32_t stored_len;
static unsigned writes;
static bool fail_write;
static uint8_t response[64];
static uint16_t response_len;
static pthread_mutex_t response_lock = PTHREAD_MUTEX_INITIALIZER;
static atomic_bool producer_done;
static atomic_bool rule_writer_done;
static atomic_uint session_generation = 2u;

static void *replace_active_rules(void *unused)
{
    (void)unused;
    rgb_rules_s rules = {.count = 1};
    rules.rules[0] = (rgb_rule_s){.when_all = RGB_RULE_CONTEXT_CONNECTED,
                                  .group = RGB_RULE_ALL_GROUPS,
                                  .profile_mask = 1};
    for (unsigned i = 0; i < 20000; ++i)
    {
        rules.rules[0].rgb = (i & 1u) ? 0x123456u : 0xabcdefu;
        assert(rgb_rules_save(&rules));
    }
    atomic_store_explicit(&rule_writer_done, true, memory_order_release);
    return NULL;
}

static void *read_active_rules(void *unused)
{
    (void)unused;
    while (!atomic_load_explicit(&rule_writer_done, memory_order_acquire))
    {
        uint32_t color = 0;
        if (rgb_rules_active_color(RGB_RULE_CONTEXT_CONNECTED, 0, 0, &color))
            assert(color == 0x123456u || color == 0xabcdefu);
        rgb_rules_s snapshot;
        if (rgb_rules_snapshot(&snapshot))
        {
            assert(snapshot.count == 1);
            assert(rgb_rules_pick(&snapshot,
                                  rgb_rules_live_context(RGB_RULE_CONTEXT_CONNECTED),
                                  0, 0, &color));
            assert(color == 0x123456u || color == 0xabcdefu);
        }
        (void)rgb_rules_any_active();
    }
    return NULL;
}

const webusb_sink_s *webusb_get_sink(void) { return NULL; }
webusb_session_s webusb_session_capture(void)
{
    return (webusb_session_s){NULL, atomic_load(&session_generation)};
}
bool webusb_session_current(webusb_session_s session)
{
    return session.sink == NULL && session.generation == atomic_load(&session_generation);
}
bool webusb_send_bulk_session(webusb_session_s session,
                              const uint8_t *data, uint16_t size)
{
    if (!webusb_session_current(session))
        return false;
    webusb_send_bulk(data, size);
    return true;
}
void webusb_send_bulk(const uint8_t *data, uint16_t size)
{
    assert(size <= sizeof(response));
    assert(pthread_mutex_lock(&response_lock) == 0);
    memcpy(response, data, size);
    response_len = size;
    assert(pthread_mutex_unlock(&response_lock) == 0);
}

static void *produce_config(void *unused)
{
    (void)unused;
    uint8_t put[] = {RGB_RULES_CONFIG_ID, 1, RGB_RULES_CONFIG_PUT, 0,
                     RGB_RULE_CONTEXT_CONNECTED, 0, 0, 0, 0, 0, 0, 0,
                     0x30, 0x20, 0x10, 0, RGB_RULE_ALL_GROUPS, 1, 1, 0};
    for (unsigned i = 0; i < 20000; ++i)
    {
        put[17] = (uint8_t)(i & 1u);
        rgb_rules_config_command(put, sizeof(put));
    }
    atomic_store_explicit(&producer_done, true, memory_order_release);
    return NULL;
}

static void *consume_config(void *unused)
{
    (void)unused;
    while (!atomic_load_explicit(&producer_done, memory_order_acquire))
        rgb_rules_config_task();
    for (unsigned i = 0; i < 10; ++i)
        rgb_rules_config_task();
    return NULL;
}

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
    rgb_rules_s frame;
    assert(rgb_rules_snapshot(&frame));
    assert(rgb_rules_pick_snapshot(&frame, RGB_RULE_CONTEXT_CHARGING, 0, 2, &rgb) &&
           rgb == 0x405060);
    assert(!rgb_rules_pick_snapshot(&frame, RGB_RULE_CONTEXT_CHARGING, 0, 32, &rgb));
    rgb_rules_set_fault_active(true);
    assert(rgb_rules_active_color(RGB_RULE_CONTEXT_CHARGING, 0, 2, &rgb) && rgb == 0x708090);
    rgb_rules_set_fault_active(false);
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
    assert(rgb_rules_low_battery_percent(NULL) == 20 &&
           rgb_rules_low_battery_percent(&loaded) == 20);
    assert(stored[4] == 2 && stored[7] == 20);
    // A version-one optional record migrates without changing rule bytes.
    stored[4] = 1;
    stored[7] = 0;
    assert(rgb_rules_load(&loaded) && loaded.count == 6 &&
           loaded.low_battery_percent == 20);
    assert(rgb_rules_save(&loaded) && stored[4] == 2 && stored[7] == 20);
    loaded.low_battery_percent = 4;
    assert(!rgb_rules_save(&loaded));
    loaded.low_battery_percent = 51;
    assert(!rgb_rules_save(&loaded));
    loaded.low_battery_percent = 20;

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

    uint8_t header[] = {RGB_RULES_CONFIG_ID, 1, RGB_RULES_CONFIG_HEADER};
    webusb_session_s stale_admission = webusb_session_capture();
    atomic_fetch_add(&session_generation, 2u);
    response_len = 0;
    rgb_rules_config_command_session(header, sizeof(header), stale_admission);
    assert(!rgb_rules_config_task() && response_len == 0);
    rgb_rules_config_command(header, sizeof(header));
    assert(response_len == 0); // All extension replies run on the settings task.
    assert(rgb_rules_config_task() && response_len == 5 && response[4] == 6);
    response_len = 0;
    rgb_rules_config_command(header, sizeof(header));
    atomic_fetch_add(&session_generation, 2u); // Same USB sink, later session.
    assert(rgb_rules_config_task() && response_len == 0);
    rgb_rules_config_command(header, sizeof(header));
    assert(rgb_rules_config_task() && response_len == 5);
    uint8_t read[] = {RGB_RULES_CONFIG_ID, 1, RGB_RULES_CONFIG_RULE, 0};
    rgb_rules_config_command(read, sizeof(read));
    assert(rgb_rules_config_task() && response_len == 21 && response[4] == 0);
    assert(response[13] == 0x30 && response[14] == 0x20 && response[15] == 0x10);
    uint8_t put[] = {RGB_RULES_CONFIG_ID, 1, RGB_RULES_CONFIG_PUT, 0,
                     RGB_RULE_CONTEXT_CONNECTED, 0, 0, 0, 0, 0, 0, 0,
                     0x30, 0x20, 0x10, 0, RGB_RULE_ALL_GROUPS, 5, 1, 0};
    unsigned before = writes;
    response_len = 0;
    rgb_rules_config_command(put, sizeof(put));
    atomic_fetch_add(&session_generation, 2u);
    assert(rgb_rules_config_task() && writes == before && response_len == 0);
    rgb_rules_config_command(put, sizeof(put));
    assert(writes == before);
    rgb_rules_config_command(put, sizeof(put));
    assert(response[3] == 2); // Busy request cannot replace queued rule.
    assert(rgb_rules_config_task() && response[3] == 0 && writes == before + 1);
    assert(rgb_rules_load(&loaded) && loaded.rules[0].priority == 5);
    uint8_t threshold_read[] = {RGB_RULES_CONFIG_ID, 1,
                                RGB_RULES_CONFIG_THRESHOLD_READ};
    rgb_rules_config_command(threshold_read, sizeof(threshold_read));
    assert(rgb_rules_config_task() && response_len == 5 && response[3] == 0 &&
           response[4] == 20);
    uint8_t threshold_set[] = {RGB_RULES_CONFIG_ID, 1,
                               RGB_RULES_CONFIG_THRESHOLD_SET, 4};
    before = writes;
    rgb_rules_config_command(threshold_set, sizeof(threshold_set));
    assert(response[3] == 1 && writes == before);
    threshold_set[3] = 35;
    rgb_rules_config_command(threshold_set, sizeof(threshold_set));
    assert(rgb_rules_config_task() && response[3] == 0 && response[4] == 35 &&
           writes == before + 1);
    assert(rgb_rules_load(&loaded) && loaded.low_battery_percent == 35);
    rgb_rules_config_command(threshold_read, sizeof(threshold_read));
    assert(rgb_rules_config_task() && response[4] == 35);
    before = writes;
    rgb_rules_config_command(threshold_set, sizeof(threshold_set));
    assert(rgb_rules_config_task() && writes == before); // No unchanged flash write.
    threshold_set[3] = 40;
    fail_write = true;
    rgb_rules_config_command(threshold_set, sizeof(threshold_set));
    assert(rgb_rules_config_task() && response[3] == 3);
    fail_write = false;
    assert(rgb_rules_load(&loaded) && loaded.low_battery_percent == 35);
    put[17] = 6;
    fail_write = true;
    rgb_rules_config_command(put, sizeof(put));
    assert(rgb_rules_config_task() && response[3] == 3);
    fail_write = false;
    assert(rgb_rules_load(&loaded) && loaded.rules[0].priority == 5);
    uint8_t clear[] = {RGB_RULES_CONFIG_ID, 1, RGB_RULES_CONFIG_CLEAR};
    rgb_rules_config_command(clear, sizeof(clear));
    rgb_rules_config_fail_pending();
    assert(response[3] == 3 && !rgb_rules_config_task());
    rgb_rules_config_command(clear, sizeof(clear));
    assert(rgb_rules_config_task() && response[3] == 0);
    assert(rgb_rules_load(&loaded) && loaded.count == 0 &&
           loaded.low_battery_percent == 35); // CLEAR preserves the lighting threshold.
    assert(!rgb_rules_any_active());
    put[18] = 0; // A rule with no profile is rejected before a write.
    before = writes;
    rgb_rules_config_command(put, sizeof(put));
    assert(response[3] == 1 && writes == before);
    put[18] = 1;
    for (uint8_t index = 0; index < RGB_RULES_MAX; ++index)
    {
        put[3] = index;
        put[17] = index;
        rgb_rules_config_command(put, sizeof(put));
        assert(rgb_rules_config_task() && response[3] == 0);
    }
    rgb_rules_config_command(header, sizeof(header));
    assert(rgb_rules_config_task() && response[4] == RGB_RULES_MAX);
    put[3] = RGB_RULES_MAX;
    rgb_rules_config_command(put, sizeof(put));
    assert(response[3] == 1); // Fixed capacity cannot overflow.
    uint8_t del[] = {RGB_RULES_CONFIG_ID, 1, RGB_RULES_CONFIG_DELETE, 0};
    rgb_rules_config_command(del, sizeof(del));
    assert(rgb_rules_config_task() && response[3] == 0);
    assert(rgb_rules_load(&loaded) && loaded.count == RGB_RULES_MAX - 1u &&
           loaded.rules[0].priority == 1);

    stored[4] = 3; // Future version: preserve bytes, disable rules on init.
    assert(!rgb_rules_load(&unchanged) && unchanged.count == 99);
    rgb_rules_init();
    assert(!rgb_rules_any_active());
    rgb_rules_config_command(header, sizeof(header));
    assert(rgb_rules_config_task() && response[3] == 3);
    rgb_rules_config_command(clear, sizeof(clear));
    assert(rgb_rules_config_task() && response[3] == 0);
    pthread_t producer, consumer;
    assert(pthread_create(&producer, NULL, produce_config, NULL) == 0);
    assert(pthread_create(&consumer, NULL, consume_config, NULL) == 0);
    assert(pthread_join(producer, NULL) == 0);
    assert(pthread_join(consumer, NULL) == 0);
    assert(rgb_rules_load(&loaded) && loaded.count == 1 &&
           loaded.rules[0].profile_mask == 1);
    stored[4] = 1;
    --stored_len;
    assert(!rgb_rules_load(&unchanged) && unchanged.count == 99);
    stored_len = 0;
    rgb_rules_init();
    pthread_t rule_writer, rule_reader;
    assert(pthread_create(&rule_writer, NULL, replace_active_rules, NULL) == 0);
    assert(pthread_create(&rule_reader, NULL, read_active_rules, NULL) == 0);
    assert(pthread_join(rule_writer, NULL) == 0);
    assert(pthread_join(rule_reader, NULL) == 0);
    assert(rgb_rules_active_color(RGB_RULE_CONTEXT_CONNECTED, 0, 0, &rgb));
    assert(rgb == 0x123456u || rgb == 0xabcdefu);
    puts("PASS versioned RGB rule persistence and selection");
    return 0;
}
