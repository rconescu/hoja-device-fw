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
static atomic_bool writer_done;
static const webusb_sink_s sink = {0};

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
void webusb_send_bulk(const uint8_t *data, uint16_t size)
{
    assert(size == 5 && data[0] == CONSOLE_HOSTS_CONTROL_ID && data[1] == 1);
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
    return 0;
}
