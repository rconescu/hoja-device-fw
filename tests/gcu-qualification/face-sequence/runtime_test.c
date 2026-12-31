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
#include "input/face_sequence_v5.h"
#include "input/face_sequence_config.h"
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
static atomic_bool done;
static face_sequence_s profiles[FACE_SEQUENCE_PROFILE_COUNT];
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
    uint8_t read_cmd[] = {FACE_SEQUENCE_CONFIG_ID, 1, FACE_SEQUENCE_CONFIG_READ, 1};
    face_sequence_config_command(read_cmd, sizeof(read_cmd));
    assert(response_len == 41 && response[0] == FACE_SEQUENCE_CONFIG_ID &&
           response[3] == 0 && response[4] == 1 && response[5] == 9 &&
           response[6] == 1 && response[9] == 2 && response[11] == 100);
    uint8_t set_cmd[40] = {FACE_SEQUENCE_CONFIG_ID, 1, FACE_SEQUENCE_CONFIG_SET, 1,
                           9, 1, 0, 0, 4, 0, 120, 0};
    webusb_session_s stale_admission = webusb_session_capture();
    atomic_fetch_add(&session_generation, 2u);
    response_len = 0;
    unsigned before = writes;
    face_sequence_config_command_session(set_cmd, sizeof(set_cmd), stale_admission);
    assert(!face_sequence_config_task() && writes == before && response_len == 0);
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(response_len == 0 && writes == before); // Queued, no flash on callback.
    atomic_fetch_add(&session_generation, 2u);
    assert(face_sequence_config_task() && writes == before && response_len == 0);
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(response_len == 5 && response[3] == 2); // Busy.
    assert(face_sequence_config_task() && response[3] == 0 && writes == before + 1);
    face_sequence_config_command(read_cmd, sizeof(read_cmd));
    assert(response_len == 41 && response[9] == 4 && response[11] == 120);
    mapper_input_s mapped = {0};
    face_sequence_runtime_apply(1, 1, true, 1000, &mapped); // Rearm after save.
    mapped.presses[0] = mapped.presses[3] = true;
    face_sequence_runtime_apply(1, 1, true, 2000, &mapped);
    assert(mapped.presses[2] && !mapped.presses[0] && !mapped.presses[3]);
    mapped = (mapper_input_s){0};
    mapped.presses[0] = mapped.presses[3] = true;
    face_sequence_runtime_apply(1, 1, true, 3000, &mapped);
    assert(mapped.presses[2]); // Same cached generation continues the step.
#if defined(HOJA_GCU_R4K_HOST_PROFILE) && HOJA_GCU_R4K_HOST_PROFILE
    handoff_state = PROFILES_HOST_HANDOFF_FAILED;
    mapped = (mapper_input_s){0};
    mapped.presses[0] = mapped.presses[3] = true;
    face_sequence_runtime_apply(1, 1, true, 3500, &mapped);
    assert(mapped.presses[0] && mapped.presses[3] && !mapped.presses[2]);
    handoff_state = PROFILES_HOST_HANDOFF_PENDING;
    face_sequence_runtime_apply(1, 1, true, 3750, &mapped);
    assert(mapped.presses[0] && mapped.presses[3] && !mapped.presses[2]);
    handoff_state = PROFILES_HOST_HANDOFF_READY;
#endif
    mapped = (mapper_input_s){0};
    mapped.presses[0] = mapped.presses[3] = true;
    face_sequence_runtime_apply(1, 0, true, 4000, &mapped);
    assert(mapped.presses[0] && mapped.presses[3] && !mapped.presses[2]);
    set_cmd[3] = 0;
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(response_len == 5 && response[3] == 1); // Profile zero is safe.
    set_cmd[3] = 1;
    set_cmd[16] = 1; // Nonzero unused step is not a canonical record.
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(response[3] == 1);
    set_cmd[16] = 0;
    set_cmd[8] = 2; // Change the saved rule so failed-write injection reaches flash.
    profiles[1].steps[0].face_mask = 1;
    fail_write = true;
    assert(!face_sequence_runtime_save(profiles));
    assert(face_sequence_runtime_get(readback) && readback[1].steps[0].face_mask == 4);
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(face_sequence_config_task() && response[3] == 3);
    fail_write = false;
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    face_sequence_config_fail_pending();
    assert(response[3] == 3 && !face_sequence_config_task());
    // Version 2 reuses the same private record slot. Older B5 clients cannot
    // silently edit or misread an extended Switch-safe output profile.
    profiles[1].reserved = FACE_SEQUENCE_EXTENDED_FORMAT;
    profiles[1].steps[0].face_mask = 0;
    profiles[1].steps[0].reserved = 1; // Switch L, slot 8.
    assert(face_sequence_runtime_save(profiles));
    assert(stored[4] == 2 && stored[5] == 0); // Extended record version.
    uint8_t read_v2[] = {FACE_SEQUENCE_CONFIG_ID, 2, FACE_SEQUENCE_CONFIG_READ, 1};
    face_sequence_config_command(read_v2, sizeof(read_v2));
    assert(response_len == 41 && response[1] == 2 && response[7] == 2 &&
           response[9] == 0 && response[10] == 1);
    face_sequence_config_command(read_cmd, sizeof(read_cmd));
    assert(response_len == 5 && response[3] == 1);
    set_cmd[6] = 2; set_cmd[8] = 0; set_cmd[9] = 1;
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(response_len == 5 && response[3] == 1); // Legacy write refused.
    set_cmd[1] = 2;
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(face_sequence_config_task() && response[1] == 2 && response[3] == 0);
    mapper_input_s switch_output = {0};
    face_sequence_runtime_apply_switch(1, 1, true, 5000, &switch_output);
    switch_output.presses[0] = switch_output.presses[3] = true;
    face_sequence_runtime_apply_switch(1, 1, true, 6000, &switch_output);
    assert(switch_output.presses[8] && !switch_output.presses[0] &&
           !switch_output.presses[3] && !switch_output.presses[14]);
    // V3 records remain in the same atomic slot; older B5 versions refuse
    // this single-button assignment rather than silently treating it as v2.
    profiles[1].reserved = FACE_SEQUENCE_SINGLE_TRIGGER_FORMAT;
    profiles[1].trigger_mask = 1;
    assert(face_sequence_runtime_save(profiles));
    assert(stored[4] == 3 && stored[5] == 0);
    face_sequence_config_command(read_v2, sizeof(read_v2));
    assert(response_len == 5 && response[3] == 1);
    uint8_t read_v3[] = {FACE_SEQUENCE_CONFIG_ID, 3, FACE_SEQUENCE_CONFIG_READ, 1};
    face_sequence_config_command(read_v3, sizeof(read_v3));
    assert(response_len == 41 && response[1] == 3 && response[7] == 3);
    set_cmd[1] = 2;
    set_cmd[4] = 1; set_cmd[6] = 3;
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(response_len == 5 && response[3] == 1);
    set_cmd[1] = 3;
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(face_sequence_config_task() && response[1] == 3 && response[3] == 0);
    profiles[1].reserved = FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT;
    profiles[1].trigger_mask = 8;
    assert(face_sequence_runtime_save(profiles));
    assert(stored[4] == 4 && stored[5] == 0);
    face_sequence_config_command(read_v3, sizeof(read_v3));
    assert(response_len == 5 && response[3] == 1);
    uint8_t read_v4[] = {FACE_SEQUENCE_CONFIG_ID, 4, FACE_SEQUENCE_CONFIG_READ, 1};
    face_sequence_config_command(read_v4, sizeof(read_v4));
    assert(response_len == 41 && response[1] == 4 && response[7] == 4);
    set_cmd[1] = 4; set_cmd[4] = 8; set_cmd[6] = 4;
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(face_sequence_config_task() && response[1] == 4 && response[3] == 0);
    uint8_t saved_v4[152];
    assert(stored_len == sizeof(saved_v4));
    memcpy(saved_v4, stored, sizeof(saved_v4));
    const unsigned writes_before_future = writes;
    stored[4] = 6; // Unknown future record is disabled, not rewritten.
    face_sequence_runtime_init();
    assert(!face_sequence_runtime_get(readback));
    assert(!face_sequence_runtime_save(profiles));
    assert(writes == writes_before_future);
    face_sequence_config_command(read_cmd, sizeof(read_cmd));
    assert(response_len == 5 && response[3] == 3);
    stored[4] = 5; // V5 header without its required suffix is also rejected.
    face_sequence_runtime_init();
    assert(!face_sequence_runtime_get(readback));
    assert(!face_sequence_runtime_save(profiles) && writes == writes_before_future);
    // A rollback can only recover this profile after restoring the exact
    // prior private record. It must not silently rewrite an unknown version.
    memcpy(stored, saved_v4, sizeof(saved_v4));
    face_sequence_runtime_init();
    assert(face_sequence_runtime_get(readback));
    assert(readback[1].reserved == FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT);
    assert(writes == writes_before_future);
    // A valid V5 record keeps the legacy rule active for a V4 runtime, but
    // neither its direct save nor the old B5 editor may erase the V5 suffix.
    macro_v5_record_s migration = {0};
    memcpy(migration.legacy, readback, sizeof(readback));
    migration.legacy[1] = (face_sequence_s){.trigger_mask = 9, .count = 1};
    migration.legacy[1].steps[0].face_mask = 2;
    migration.legacy[1].steps[0].duration_ms = 100;
    migration.count = 1;
    macro_v5_assignment_s *assignment = &migration.entries[0];
    assignment->profile = 1;
    // A legacy Switch rule in this profile may coexist with a Wii-only V5
    // assignment. A same-profile Switch V5 rule would be rejected.
    assignment->mode = MACRO_V5_MODE_WII_NUNCHUK;
    assignment->trigger_code = WII_CODE_A;
    assignment->count = 1;
    for (unsigned i = 0; i < FACE_SEQUENCE_MAX_STEPS; ++i)
        assignment->steps[i].analog_code = 0xff;
    assignment->steps[0].digital_mask = UINT64_C(1) << WII_CODE_B;
    assignment->steps[0].duration_ms = 100;
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    size_t encoded_len = 0;
    assert(macro_v5_encode(&migration, &policy, stored, sizeof(stored), &encoded_len));
    stored_len = (uint32_t)encoded_len;
    face_sequence_runtime_init();
    assert(face_sequence_runtime_get(readback));
    assert(readback[1].trigger_mask == 9 && readback[1].count == 1);
    mapper_input_s v5_legacy = {0};
    face_sequence_runtime_apply_switch(1, 1, true, 7000, &v5_legacy);
    v5_legacy.presses[0] = v5_legacy.presses[3] = true;
    face_sequence_runtime_apply_switch(1, 1, true, 8000, &v5_legacy);
    assert(v5_legacy.presses[1] && !v5_legacy.presses[0] &&
           !v5_legacy.presses[3]);
    assert(!face_sequence_runtime_save(readback) && writes == writes_before_future);
    face_sequence_config_command(read_v4, sizeof(read_v4));
    assert(response_len == 41 && response[3] == 0);
    face_sequence_config_command(set_cmd, sizeof(set_cmd));
    assert(face_sequence_config_task() && response[3] == 3 &&
           writes == writes_before_future);
    assert(stored_len == encoded_len && stored[4] == 5);
    memcpy(stored, saved_v4, sizeof(saved_v4));
    stored_len = sizeof(saved_v4);
    face_sequence_runtime_init();
    assert(face_sequence_runtime_get(readback) &&
           readback[1].reserved == FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT);
    stored_len = 0;
    face_sequence_runtime_init();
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
