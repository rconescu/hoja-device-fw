#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <pthread.h>
#include <stdatomic.h>

#include "hal/record_hal.h"
#include "input/turbo_runtime.h"
#include "input/turbo_config.h"
#include "usb/webusb.h"
#if defined(HOJA_GCU_R4K_HOST_PROFILE) && HOJA_GCU_R4K_HOST_PROFILE
#include "utilities/profiles.h"
static profiles_host_handoff_state_t handoff_state = PROFILES_HOST_HANDOFF_READY;
profiles_host_handoff_state_t profiles_host_handoff_state(void) { return handoff_state; }
#endif

static uint8_t stored[RECORD_HAL_PAYLOAD_MAX_LEN];
static uint32_t stored_len;
static unsigned writes;
static bool fail_write;
static uint8_t response[64];
static uint16_t response_len;
static atomic_uint session_generation = 2u;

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
    memcpy(response, data, size);
    response_len = size;
}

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
        turbo_profile_s snapshot[TURBO_PROFILE_COUNT];
        if (turbo_runtime_get(snapshot))
            for (uint8_t profile = 0; profile < TURBO_PROFILE_COUNT; ++profile)
                assert(turbo_profile_valid(&snapshot[profile], profile));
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
    uint8_t read_cmd[] = {TURBO_CONFIG_ID, TURBO_CONFIG_VERSION, TURBO_CONFIG_READ};
    uint8_t capabilities_cmd[] = {TURBO_CONFIG_ID, TURBO_CONFIG_VERSION,
                                  TURBO_CONFIG_CAPABILITIES};
    turbo_config_command(capabilities_cmd, sizeof(capabilities_cmd));
    assert(response_len == 5 && response[3] == 0 && response[4] == TURBO_TOGGLE_MODE);
    turbo_config_command(read_cmd, sizeof(read_cmd));
    assert(response_len == 20 && response[3] == 0 && response[8] == 1 &&
           response[9] == 50 && response[10] == 100);
    uint8_t invalid_cmd[] = {TURBO_CONFIG_ID, TURBO_CONFIG_VERSION, TURBO_CONFIG_SET,
                             0, 1, 50, 100, 0};
    turbo_config_command(invalid_cmd, sizeof(invalid_cmd));
    assert(response_len == 5 && response[3] == 1 && writes == 1);
    uint8_t set_cmd[] = {TURBO_CONFIG_ID, TURBO_CONFIG_VERSION, TURBO_CONFIG_SET,
                         2, 2, 50, 100, 0};
    webusb_session_s stale_admission = webusb_session_capture();
    atomic_fetch_add(&session_generation, 2u);
    response_len = 0;
    turbo_config_command_session(set_cmd, sizeof(set_cmd), stale_admission);
    assert(!turbo_config_task() && writes == 1 && response_len == 0);
    unsigned stale_writes = writes;
    response_len = 0;
    turbo_config_command(set_cmd, sizeof(set_cmd));
    atomic_fetch_add(&session_generation, 2u);
    assert(turbo_config_task() && writes == stale_writes && response_len == 0);
    turbo_config_command(set_cmd, sizeof(set_cmd));
    assert(writes == 1); // No flash write in the transport callback.
    turbo_config_command(set_cmd, sizeof(set_cmd));
    assert(response[3] == 2); // A second request cannot replace a queued one.
    assert(turbo_config_task() && response[3] == 0 && writes == 2);
    assert(!turbo_config_task());
    turbo_config_command(read_cmd, sizeof(read_cmd));
    assert(response[12] == 2 && response[13] == 50 && response[14] == 100);
    turbo_config_command(set_cmd, sizeof(set_cmd));
    assert(turbo_config_task() && writes == 2); // No-op avoids flash wear.
    set_cmd[6] = 40;
    fail_write = true;
    turbo_config_command(set_cmd, sizeof(set_cmd));
    assert(turbo_config_task() && response[3] == 3 && writes == 3);
    fail_write = false;
    turbo_config_command(read_cmd, sizeof(read_cmd));
    assert(response[14] == 100); // Failed flash write retains prior setting.
    turbo_config_command(set_cmd, sizeof(set_cmd));
    turbo_config_fail_pending();
    assert(response[3] == 3 && writes == 3);
    assert(!turbo_config_task());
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
#if defined(HOJA_GCU_R4K_HOST_PROFILE) && HOJA_GCU_R4K_HOST_PROFILE
    handoff_state = PROFILES_HOST_HANDOFF_FAILED;
    value = face(true);
    turbo_runtime_apply(0, 1, true, 53500, &value);
    assert(value.presses[0] && value.inputs[0] == 4095);
    handoff_state = PROFILES_HOST_HANDOFF_PENDING;
    value = face(true);
    turbo_runtime_apply(0, 1, true, 53750, &value);
    assert(value.presses[0] && value.inputs[0] == 4095);
    handoff_state = PROFILES_HOST_HANDOFF_READY;
#endif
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

    settings[1].period_ms = 100;
    settings[1].face_mask |= TURBO_TOGGLE_MODE;
    assert(turbo_runtime_save(settings));
    assert(stored[4] == 2 && stored[5] == 0);
    turbo_runtime_init(); // Version 2 survives restart.
    turbo_profile_s loaded[TURBO_PROFILE_COUNT];
    assert(turbo_runtime_get(loaded) && loaded[1].face_mask ==
           (1u | TURBO_TOGGLE_MODE));
    stored[4] = 1; // A legacy record cannot silently acquire toggle semantics.
    turbo_runtime_init();
    assert(!turbo_runtime_get(loaded));
    stored[4] = 2;
    turbo_runtime_init();
    assert(turbo_runtime_get(loaded));
    value = face(false);
    turbo_runtime_apply(0, 1, true, 200000, &value);
    value = face(true);
    turbo_runtime_apply(0, 1, true, 201000, &value);
    value = face(false);
    turbo_runtime_apply(0, 1, true, 202000, &value);
    assert(value.presses[0]); // Toggle persists after physical release.
    settings[1].face_mask &= (uint8_t)~TURBO_TOGGLE_MODE;
    assert(turbo_runtime_save(settings));
    assert(stored[4] == 1 && stored[5] == 0); // Hold-only remains downgrade-readable.

    pthread_t writer, reader;
    assert(pthread_create(&writer, NULL, write_profiles, NULL) == 0);
    assert(pthread_create(&reader, NULL, read_reports, NULL) == 0);
    assert(pthread_join(writer, NULL) == 0);
    assert(pthread_join(reader, NULL) == 0);

    stored[4] = 3; // Unsupported future schema disables automation, keeps bytes.
    const unsigned writes_before_future = writes;
    uint8_t future_record[sizeof(stored)];
    memcpy(future_record, stored, sizeof(stored));
    turbo_runtime_init();
    value = face(true);
    turbo_runtime_apply(0, 1, true, 211000, &value);
    assert(value.presses[0]);
    turbo_profile_s future_profiles[TURBO_PROFILE_COUNT];
    assert(!turbo_runtime_get(future_profiles));
    assert(!turbo_runtime_save(settings));
    turbo_config_command(read_cmd, sizeof(read_cmd));
    assert(response_len == 5 && response[3] == 2);
    turbo_config_command(set_cmd, sizeof(set_cmd));
    assert(turbo_config_task() && response_len == 5 && response[3] == 2);
    assert(writes == writes_before_future);
    assert(memcmp(stored, future_record, sizeof(stored)) == 0);
    puts("PASS power-safe turbo settings and safe default");
    return 0;
}
