#include "grip_trace.h"

#include <string.h>

#if defined(GCU_GRIP_TRACE_HOST_TEST)
#include <assert.h>
#include <pthread.h>
typedef pthread_mutex_t critical_section_t;
static void critical_section_init(critical_section_t *lock) { assert(!pthread_mutex_init(lock, NULL)); }
static void critical_section_enter_blocking(critical_section_t *lock) { assert(!pthread_mutex_lock(lock)); }
static void critical_section_exit(critical_section_t *lock) { assert(!pthread_mutex_unlock(lock)); }
#define GRIP_RETAINED
extern uint32_t time_us_32(void);
#else
#include "pico/platform/sections.h"
#include "pico/sync.h"
#include "pico/time.h"
#define GRIP_RETAINED __attribute__((section(".uninitialized_data.gcu_grip_trace")))
#endif

enum { RING_LEN = 16, PAGE_LEN = 7, TRACE_ID = 0xB8, TRACE_VERSION = 1 };
#define TRACE_MAGIC 0x31505247u // "GRP1" in little-endian RAM

typedef struct {
    uint32_t time_us;
    uint16_t aux;
    uint8_t event;
    uint8_t detail;
} trace_event_s;

typedef struct {
    uint32_t magic;
    uint32_t magic_inverse;
    uint32_t next;
    trace_event_s ring[RING_LEN];
} trace_keep_s;

// Pico's NOLOAD section survives an RP2040 software reset while RAM remains
// powered. A battery ship-mode shutdown does not preserve it.
static trace_keep_s GRIP_RETAINED _keep;
static critical_section_t _lock;
static bool _ready;

void gcu_grip_trace_init(void)
{
    critical_section_init(&_lock);
    if (_keep.magic != TRACE_MAGIC || _keep.magic_inverse != ~TRACE_MAGIC) {
        memset(&_keep, 0, sizeof(_keep));
        _keep.magic = TRACE_MAGIC;
        _keep.magic_inverse = ~TRACE_MAGIC;
    }
    _ready = true;
    gcu_grip_trace_note(GCU_GRIP_TRACE_BOOT, 0, 0);
}

void gcu_grip_trace_note(uint8_t event, uint8_t detail, uint16_t aux)
{
    if (!_ready) return;
    critical_section_enter_blocking(&_lock);
    trace_event_s *slot = &_keep.ring[_keep.next % RING_LEN];
    slot->time_us = time_us_32();
    slot->aux = aux;
    slot->event = event;
    slot->detail = detail;
    ++_keep.next;
    critical_section_exit(&_lock);
}

bool gcu_grip_trace_page(uint8_t page, uint8_t out[64])
{
    if (!_ready || page > 2 || !out) return false;
    memset(out, 0, 64);
    critical_section_enter_blocking(&_lock);
    const uint32_t next = _keep.next;
    const uint32_t total = next < RING_LEN ? next : RING_LEN;
    const uint32_t first = next - total;
    const uint32_t offset = page * PAGE_LEN;
    const uint32_t count = offset < total ?
        ((total - offset) < PAGE_LEN ? total - offset : PAGE_LEN) : 0;
    out[0] = TRACE_ID;
    out[1] = TRACE_VERSION;
    out[2] = page;
    out[3] = (uint8_t)count;
    for (unsigned i = 0; i < 4; ++i)
        out[4 + i] = (uint8_t)(next >> (8 * i));
    for (uint32_t i = 0; i < count; ++i) {
        const trace_event_s *slot = &_keep.ring[(first + offset + i) % RING_LEN];
        uint8_t *dst = &out[8 + i * 8];
        for (unsigned b = 0; b < 4; ++b)
            dst[b] = (uint8_t)(slot->time_us >> (8 * b));
        dst[4] = slot->event;
        dst[5] = slot->detail;
        dst[6] = (uint8_t)slot->aux;
        dst[7] = (uint8_t)(slot->aux >> 8);
    }
    critical_section_exit(&_lock);
    return true;
}
