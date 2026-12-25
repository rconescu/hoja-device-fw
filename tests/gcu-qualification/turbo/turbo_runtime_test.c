#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <pthread.h>

#include "hal/record_hal.h"
#include "input/turbo_runtime.h"

static uint8_t stored[RECORD_HAL_PAYLOAD_MAX_LEN];
static uint32_t stored_len;
static unsigned writes;
static bool fail_write;

const uint8_t *record_hal_find(uint16_t id, uint32_t *len)
{
    assert(id == RECORD_HAL_ID_TURBO);
    if (len) *len = stored_len;
    return stored_len ? stored : NULL;
}

bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    assert(id == RECORD_HAL_ID_TURBO && count == 1 && parts[0].len <= sizeof(stored));
    ++writes;
    if (fail_write) return false;
    memcpy(stored, parts[0].data, parts[0].len);
    stored_len = parts[0].len;
    return true;
}

static mapper_input_s face(bool pressed)
{
    mapper_input_s value = {0};
    value.presses[0] = pressed;
    value.inputs[0] = pressed ? 4095 : 0;
    return value;
}

static void *write_profiles(void *unused)
{
    (void)unused;
    turbo_profile_s profiles[TURBO_PROFILE_COUNT] = {0};
    for (unsigned i = 0; i < 10000; ++i)
    {
        profiles[1] = i & 1u ? (turbo_profile_s){.face_mask = 1, .period_ms = 40,
                                                  .duty_percent = 25} :
                              (turbo_profile_s){0};
        assert(turbo_runtime_save(profiles));
    }
    return NULL;
}

static void *read_reports(void *unused)
{
    (void)unused;
    for (unsigned i = 0; i < 100000; ++i)
    {
        mapper_input_s value = face(true);
        value.presses[SWITCH_CODE_HOME] = true;
        turbo_runtime_apply(0, 1, true, (uint64_t)i * 1000u, &value);
        assert(value.presses[SWITCH_CODE_HOME]);
    }
    return NULL;
}

int main(void)
{
    assert(RECORD_HAL_IDS == 10 && RECORD_HAL_ID_TURBO == 9);
    turbo_runtime_init();
    mapper_input_s value = face(true);
    turbo_runtime_apply(0, 1, true, 0, &value);
    assert(value.presses[0]); // Missing record is safe.

    turbo_profile_s settings[TURBO_PROFILE_COUNT] = {0};
    settings[1] = (turbo_profile_s){.face_mask = 1, .duty_percent = 50, .period_ms = 100};
    settings[0] = settings[1];
    assert(!turbo_runtime_save(settings) && writes == 0); // Profile one is never automated.
    settings[0] = (turbo_profile_s){0};
    assert(turbo_runtime_save(settings) && writes == 1);
    assert(turbo_runtime_save(settings) && writes == 1); // No-op save avoids flash wear.
    value = face(true);
    turbo_runtime_apply(0, 1, true, 1000, &value);
    assert(value.presses[0]); // A config change while held needs release.
    value = face(false);
    turbo_runtime_apply(0, 1, true, 2000, &value);
    value = face(true);
    turbo_runtime_apply(0, 1, true, 3000, &value);
    value = face(true);
    turbo_runtime_apply(0, 1, true, 53000, &value);
    assert(!value.presses[0]);
    value = face(true);
    turbo_runtime_apply(1, 1, true, 53000, &value);
    assert(value.presses[0]); // A second core cannot inherit core zero's phase.
    value = face(false);
    turbo_runtime_apply(1, 1, true, 54000, &value);
    value = face(true);
    turbo_runtime_apply(1, 1, true, 55000, &value);
    assert(value.presses[0]);
    value = face(true);
    turbo_runtime_apply(2, 1, true, 105000, &value);
    assert(value.presses[0]); // An unknown core fails open to raw input.

    turbo_runtime_init(); // Simulated power cycle: complete record survives.
    value = face(false);
    turbo_runtime_apply(0, 1, true, 60000, &value);
    value = face(true);
    turbo_runtime_apply(0, 1, true, 61000, &value);
    value = face(true);
    turbo_runtime_apply(0, 1, true, 111000, &value);
    assert(!value.presses[0]);

    settings[1].period_ms = 40;
    fail_write = true;
    assert(!turbo_runtime_save(settings));
    fail_write = false;
    value = face(true);
    turbo_runtime_apply(0, 1, true, 161000, &value);
    assert(value.presses[0]); // Failed update retained old 100 ms pattern.

    pthread_t writer, reader;
    assert(pthread_create(&writer, NULL, write_profiles, NULL) == 0);
    assert(pthread_create(&reader, NULL, read_reports, NULL) == 0);
    assert(pthread_join(writer, NULL) == 0);
    assert(pthread_join(reader, NULL) == 0);

    stored[4] = 2; // Unsupported future schema disables automation, keeps bytes.
    turbo_runtime_init();
    value = face(true);
    turbo_runtime_apply(0, 1, true, 211000, &value);
    assert(value.presses[0]);
    puts("PASS power-safe turbo settings and safe default");
    return 0;
}
