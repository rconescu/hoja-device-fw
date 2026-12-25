#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include "hal/record_hal.h"
#include "input/face_sequence_runtime.h"

static uint8_t stored[RECORD_HAL_PAYLOAD_MAX_LEN];
static uint32_t stored_len;
static unsigned writes;
static bool fail_write;
static atomic_bool done;
static face_sequence_s profiles[FACE_SEQUENCE_PROFILE_COUNT];

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    assert(id == RECORD_HAL_ID_FACE_SEQUENCE);
    *len = stored_len;
    return stored_len ? stored : NULL;
}

bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    assert(id == RECORD_HAL_ID_FACE_SEQUENCE && count == 1);
    assert(parts[0].len <= sizeof(stored));
    ++writes;
    if (fail_write)
        return false;
    memcpy(stored, parts[0].data, parts[0].len);
    stored_len = parts[0].len;
    return true;
}

static void *writer(void *unused)
{
    (void)unused;
    for (unsigned i = 0; i < 10000; ++i) {
        profiles[1].steps[0].face_mask = (i & 1u) ? 1u : 2u;
        assert(face_sequence_runtime_save(profiles));
    }
    atomic_store_explicit(&done, true, memory_order_release);
    return NULL;
}

static void *reader(void *unused)
{
    (void)unused;
    uint64_t now = 0;
    while (!atomic_load_explicit(&done, memory_order_acquire)) {
        mapper_input_s mapped = {0};
        mapped.presses[0] = mapped.presses[3] = true;
        face_sequence_runtime_apply(0, 1, true, now, &mapped);
        face_sequence_s snapshot[FACE_SEQUENCE_PROFILE_COUNT];
        if (face_sequence_runtime_get(snapshot)) {
            assert(face_sequence_valid(&snapshot[1], 1));
            assert(snapshot[1].steps[0].face_mask == 1 ||
                   snapshot[1].steps[0].face_mask == 2);
        }
        now += 1000;
    }
    return NULL;
}

int main(void)
{
    assert(RECORD_HAL_IDS == 11 && RECORD_HAL_ID_FACE_SEQUENCE == 10);
    face_sequence_runtime_init();
    face_sequence_s readback[FACE_SEQUENCE_PROFILE_COUNT];
    assert(face_sequence_runtime_get(readback) && readback[1].count == 0);
    profiles[1].trigger_mask = 9;
    profiles[1].count = 1;
    profiles[1].steps[0].face_mask = 2;
    profiles[1].steps[0].duration_ms = 100;
    assert(face_sequence_runtime_save(profiles) && writes == 1);
    assert(face_sequence_runtime_save(profiles) && writes == 1);
    assert(face_sequence_runtime_get(readback) && readback[1].steps[0].face_mask == 2);
    face_sequence_runtime_init();
    assert(face_sequence_runtime_get(readback) && readback[1].count == 1);
    profiles[1].steps[0].face_mask = 1;
    fail_write = true;
    assert(!face_sequence_runtime_save(profiles));
    assert(face_sequence_runtime_get(readback) && readback[1].steps[0].face_mask == 2);
    fail_write = false;
    stored[4] = 2; // Future record version is disabled, not rewritten.
    face_sequence_runtime_init();
    assert(face_sequence_runtime_get(readback) && readback[1].count == 0);
    stored_len = 0;
    profiles[1].steps[0].face_mask = 2;
    assert(face_sequence_runtime_save(profiles));
    pthread_t a, b;
    assert(pthread_create(&a, NULL, writer, NULL) == 0);
    assert(pthread_create(&b, NULL, reader, NULL) == 0);
    assert(pthread_join(a, NULL) == 0);
    assert(pthread_join(b, NULL) == 0);
    puts("PASS face sequence persistence and atomic publication");
    return 0;
}
