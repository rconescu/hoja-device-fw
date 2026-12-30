#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <string.h>

#include "hal/record_hal.h"
#include "usb/webusb.h"
#include "utilities/console_hosts.h"

enum { REQUESTS = 20000 };
static uint8_t stored[RECORD_HAL_PAYLOAD_MAX_LEN];
static uint32_t stored_len;
static atomic_uint responses;
static atomic_uint successes;
static atomic_uint failures;
static atomic_uint last_status;
static atomic_uint last_operation;
static atomic_bool writer_done;
static atomic_uint session_generation = 2u;
static const webusb_sink_s sink = {0};

static uint32_t next_fault_byte(uint32_t *state)
{
    *state ^= *state << 13;
    *state ^= *state >> 17;
    *state ^= *state << 5;
    return *state;
}

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    assert(id == RECORD_HAL_ID_CONSOLE_HOSTS);
    if (len) *len = stored_len;
    return stored_len ? stored : NULL;
}

bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    assert(id == RECORD_HAL_ID_CONSOLE_HOSTS && count == 1 &&
           parts[0].len <= sizeof(stored));
    memcpy(stored, parts[0].data, parts[0].len);
    stored_len = parts[0].len;
    return true;
}

const webusb_sink_s *webusb_get_sink(void) { return &sink; }
webusb_session_s webusb_session_capture(void)
{
    return (webusb_session_s){&sink, atomic_load(&session_generation)};
}
bool webusb_session_current(webusb_session_s session)
{
    return session.sink == &sink && session.generation == atomic_load(&session_generation);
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
    assert(size == 5 && data[0] == CONSOLE_HOSTS_CONTROL_ID && data[1] == 1);
    atomic_store(&last_status, data[3]);
    atomic_store(&last_operation, data[2]);
    if (data[3] == 0) atomic_fetch_add(&successes, 1);
    else if (data[3] != 2) atomic_fetch_add(&failures, 1);
    atomic_fetch_add(&responses, 1);
}

static void *writer(void *unused)
{
    (void)unused;
    for (unsigned i = 0; i < REQUESTS; ++i)
    {
        const uint8_t select[] = {0xB2, 1, 1, 0xff};
        const uint8_t confirm[] = {0xB2, 1, 2, 0, 2, 2};
        if (i & 1) console_hosts_control_command(confirm, sizeof(confirm));
        else console_hosts_control_command(select, sizeof(select));
    }
    atomic_store(&writer_done, true);
    return NULL;
}

static void *consumer(void *unused)
{
    (void)unused;
    for (unsigned i = 0; i < REQUESTS * 2; ++i)
    {
        console_hosts_control_task();
        if (atomic_load(&writer_done) && atomic_load(&responses) == REQUESTS)
            break;
    }
    return NULL;
}

int main(void)
{
    const uint8_t mac[6] = {1, 2, 3, 4, 5, 6};
    const uint8_t key[16] = {9, 8, 7, 6, 5, 4, 3, 2, 1};
    assert(console_hosts_remember_classic(mac, key, 0));
    const uint8_t stale_select[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_SELECT,
                                    CONSOLE_HOSTS_AUTO};
    webusb_session_s stale_admission = webusb_session_capture();
    atomic_fetch_add(&session_generation, 2u);
    console_hosts_control_command_session(stale_select, sizeof(stale_select),
                                          stale_admission);
    console_hosts_control_task();
    assert(atomic_load(&responses) == 0u);
    pthread_t producer, task;
    assert(pthread_create(&producer, NULL, writer, NULL) == 0);
    assert(pthread_create(&task, NULL, consumer, NULL) == 0);
    assert(pthread_join(producer, NULL) == 0);
    assert(pthread_join(task, NULL) == 0);
    for (unsigned i = 0; i < REQUESTS && atomic_load(&responses) < REQUESTS; ++i)
        console_hosts_control_task();
    assert(atomic_load(&responses) == REQUESTS);
    assert(atomic_load(&successes) > 0 && atomic_load(&failures) == 0);
    console_hosts_s result;
    assert(console_hosts_load(&result) && result.count == 1);

    const uint8_t unguarded_select[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_SELECT, 0};
    console_hosts_control_command(unguarded_select, sizeof(unguarded_select));
    assert(atomic_load(&last_status) == 1);
    const uint8_t wrong_select[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_SELECT, 0,
                                    9, 2, 3, 4, 5, 6};
    console_hosts_control_command(wrong_select, sizeof(wrong_select));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 5 && console_hosts_load(&result) &&
           result.selected == CONSOLE_HOSTS_AUTO);
    const uint8_t guarded_select[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_SELECT, 0,
                                      1, 2, 3, 4, 5, 6};
    console_hosts_control_command(guarded_select, sizeof(guarded_select));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 0 && console_hosts_load(&result) &&
           result.selected == 0);
    const uint8_t replacement_mac[6] = {7, 2, 3, 4, 5, 6};
    console_hosts_control_command(guarded_select, sizeof(guarded_select));
    assert(console_hosts_forget_classic(mac));
    assert(console_hosts_remember_classic(replacement_mac, key, 0));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 5 && console_hosts_load(&result) &&
           result.selected == CONSOLE_HOSTS_AUTO);
    assert(console_hosts_forget_classic(replacement_mac));
    assert(console_hosts_remember_classic(mac, key, 0));

    const uint8_t confirm[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_CONFIRM, 0, 2, 2,
                               1, 2, 3, 4, 5, 6};
    const uint8_t wrong_confirm[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_CONFIRM, 0, 1, 0,
                                     9, 2, 3, 4, 5, 6};
    const uint8_t prior_type = result.hosts[0].console_type;
    const uint8_t prior_wake = result.hosts[0].wake;
    console_hosts_control_command(wrong_confirm, sizeof(wrong_confirm));
    console_hosts_control_task();
    assert(console_hosts_load(&result) &&
           result.hosts[0].console_type == prior_type &&
           result.hosts[0].wake == prior_wake);
    console_hosts_control_command(confirm, sizeof(confirm));
    console_hosts_control_task();
    assert(console_hosts_load(&result) &&
           result.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2 &&
           result.hosts[0].wake == CONSOLE_WAKE_SWITCH_2);
    assert(console_hosts_confirm(mac, CONSOLE_TYPE_SWITCH_2,
                                 CONSOLE_CONFIRM_USB, CONSOLE_WAKE_SWITCH_2));
    const uint8_t disable_wake[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_CONFIRM, 0, 2, 0,
                                    1, 2, 3, 4, 5, 6};
    console_hosts_control_command(disable_wake, sizeof(disable_wake));
    console_hosts_control_task();
    assert(console_hosts_load(&result) &&
           result.hosts[0].wake == CONSOLE_WAKE_NONE &&
           result.hosts[0].confirmation == CONSOLE_CONFIRM_USB);
    const uint8_t conflicting_type[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_CONFIRM, 0, 1, 0,
                                        1, 2, 3, 4, 5, 6};
    console_hosts_control_command(conflicting_type, sizeof(conflicting_type));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 6 && console_hosts_load(&result) &&
           result.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2 &&
           result.hosts[0].confirmation == CONSOLE_CONFIRM_USB);
    const uint8_t wrong_profile[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_PROFILE, 0, 2,
                                     9, 2, 3, 4, 5, 6};
    console_hosts_control_command(wrong_profile, sizeof(wrong_profile));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 5 && console_hosts_load(&result) &&
           result.hosts[0].profile == 0);
    const uint8_t guarded_profile[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_PROFILE, 0, 2,
                                       1, 2, 3, 4, 5, 6};
    console_hosts_control_command(guarded_profile, sizeof(guarded_profile));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 0 && console_hosts_load(&result) &&
           result.hosts[0].profile == 2);
    const uint8_t wrong_priority[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_PRIORITY, 0, 3,
                                      9, 2, 3, 4, 5, 6};
    console_hosts_control_command(wrong_priority, sizeof(wrong_priority));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 5 && console_hosts_load(&result) &&
           result.hosts[0].priority == 0);
    const uint8_t invalid_priority[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_PRIORITY, 0, 4,
                                        1, 2, 3, 4, 5, 6};
    console_hosts_control_command(invalid_priority, sizeof(invalid_priority));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 1 && console_hosts_load(&result) &&
           result.hosts[0].priority == 0);
    const uint8_t priority[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_PRIORITY, 0, 3,
                                1, 2, 3, 4, 5, 6};
    console_hosts_control_command(priority, sizeof(priority));
    console_hosts_control_task();
    assert(atomic_load(&last_status) == 0 && console_hosts_load(&result) &&
           result.hosts[0].priority == 3);
    const uint8_t wrong_host[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_CLEAR_CONFIRM, 0,
                                  9, 2, 3, 4, 5, 6};
    console_hosts_control_command(wrong_host, sizeof(wrong_host));
    console_hosts_control_task();
    assert(console_hosts_load(&result) &&
           result.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2);
    const uint8_t clear[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_CLEAR_CONFIRM, 0,
                             1, 2, 3, 4, 5, 6};
    console_hosts_control_command(clear, sizeof(clear));
    console_hosts_control_task();
    assert(console_hosts_load(&result) &&
           result.hosts[0].console_type == CONSOLE_TYPE_UNKNOWN &&
           result.hosts[0].confirmation == CONSOLE_CONFIRM_NONE &&
           result.hosts[0].wake == CONSOLE_WAKE_NONE &&
           result.hosts[0].profile == 2 &&
           memcmp(result.hosts[0].host_mac, mac, sizeof(mac)) == 0 &&
           memcmp(result.hosts[0].link_key, key, sizeof(key)) == 0);
    console_hosts_control_command(confirm, sizeof(confirm));
    console_hosts_control_task();
    const uint8_t malformed[] = {0xB2, 1, CONSOLE_HOSTS_CONTROL_CLEAR_CONFIRM, 0, 0};
    console_hosts_control_command(malformed, sizeof(malformed));
    console_hosts_control_task();
    assert(console_hosts_load(&result) &&
           result.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2);
    unsigned old_responses = atomic_load(&responses);
    console_hosts_control_command(clear, sizeof(clear));
    atomic_fetch_add(&session_generation, 2u); // Same transport, new link.
    console_hosts_control_task();
    assert(atomic_load(&responses) == old_responses && console_hosts_load(&result) &&
           result.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2);
    old_responses = atomic_load(&responses);
    const uint8_t capability[] = {0xB2, 1, 0, CONSOLE_HOSTS_AUTO};
    console_hosts_control_command(capability, sizeof(capability));
    assert(atomic_load(&responses) == old_responses + 1u &&
           atomic_load(&last_operation) == 0u && atomic_load(&last_status) == 0u &&
           console_hosts_load(&result) &&
           result.hosts[0].console_type == CONSOLE_TYPE_SWITCH_2);
    console_hosts_control_task();
    assert(atomic_load(&responses) == old_responses + 1u);

    // Exercise malformed and occasionally well-formed USB commands against
    // the production parser/task. Metadata may change, but no B2 command may
    // damage the bonded host identity or leave an invalid persistent record.
    uint32_t fault_state = 0x4C564831u;
    for (unsigned iteration = 0; iteration < 50000u; ++iteration)
    {
        uint8_t request[16];
        for (unsigned i = 0; i < sizeof(request); ++i)
            request[i] = (uint8_t)next_fault_byte(&fault_state);
        request[0] = CONSOLE_HOSTS_CONTROL_ID;
        request[1] = CONSOLE_HOSTS_CONTROL_VERSION;
        request[2] = (uint8_t)(next_fault_byte(&fault_state) % 6u);
        request[3] = (next_fault_byte(&fault_state) & 1u) ? 0u : CONSOLE_HOSTS_AUTO;
        const uint32_t size = next_fault_byte(&fault_state) % (sizeof(request) + 1u);
        console_hosts_control_command(request, size);
        console_hosts_control_task();
        assert(console_hosts_load(&result) && result.count == 1u &&
               (result.selected == CONSOLE_HOSTS_AUTO || result.selected == 0u) &&
               memcmp(result.hosts[0].host_mac, mac, sizeof(mac)) == 0 &&
               memcmp(result.hosts[0].link_key, key, sizeof(key)) == 0);
    }
    return 0;
}
