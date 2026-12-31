#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <string.h>
#include "hal/record_hal.h"
#include "input/face_sequence_v5.h"
#include "input/face_sequence_v5_runtime.h"
#include "utilities/profiles.h"

static uint8_t stored[MACRO_V5_MAX_BYTES];
static uint32_t stored_len;
static unsigned reads;
static profiles_host_handoff_state_t handoff = PROFILES_HOST_HANDOFF_READY;

profiles_host_handoff_state_t profiles_host_handoff_state(void) { return handoff; }

const uint8_t *record_hal_find(uint16_t id, uint32_t *length)
{
    assert(id == RECORD_HAL_ID_FACE_SEQUENCE);
    ++reads;
    *length = stored_len;
    return stored_len ? stored : NULL;
}

static void tick(uint8_t core, uint8_t profile, uint8_t mode, bool connected,
                 uint64_t now, mapper_input_s *mapped)
{
    face_sequence_v5_runtime_apply(core, profile, mode, connected, now, mapped);
}

int main(int argc, char **argv)
{
    if (argc > 1 && strcmp(argv[1], "empty") == 0) {
        face_sequence_v5_runtime_init();
        mapper_input_s idle = {0};
        idle.presses[WII_CODE_A] = true;
        tick(0, 1, MACRO_V5_MODE_WII_NUNCHUK, true, 1000, &idle);
        assert(reads == 1 && idle.presses[WII_CODE_A] &&
               !idle.presses[WII_CODE_B]);
        return 0;
    }
    macro_v5_record_s record = {0};
    record.legacy[1].trigger_mask = 9;
    record.legacy[1].count = 1;
    record.legacy[1].steps[0].face_mask = 1;
    record.legacy[1].steps[0].duration_ms = 100;
    record.count = 2;
    for (unsigned i = 0; i < record.count; ++i) {
        macro_v5_assignment_s *entry = &record.entries[i];
        entry->profile = i + 1;
        entry->mode = i ? MACRO_V5_MODE_SWPRO : MACRO_V5_MODE_WII_NUNCHUK;
        entry->trigger_code = 0;
        entry->count = 1;
        for (unsigned j = 0; j < FACE_SEQUENCE_MAX_STEPS; ++j)
            entry->steps[j].analog_code = 0xff;
        entry->steps[0].digital_mask = UINT64_C(1) << 1;
        entry->steps[0].duration_ms = 100;
    }
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    size_t length = 0;
    assert(macro_v5_encode(&record, &policy, stored, sizeof(stored), &length));
    stored_len = (uint32_t)length;
    if (argc > 1 && strcmp(argv[1], "invalid") == 0) {
        // Corrupt the mode so a legacy macro and V5 assignment compete.
        stored[MACRO_V5_HEADER_BYTES + 1] = MACRO_V5_MODE_SWPRO;
        face_sequence_v5_runtime_init();
        mapper_input_s unchanged = {0};
        unchanged.presses[SWITCH_CODE_A] = true;
        tick(0, 1, MACRO_V5_MODE_SWPRO, true, 1000, &unchanged);
        assert(reads == 1 && unchanged.presses[SWITCH_CODE_A] &&
               !unchanged.presses[SWITCH_CODE_B]);
        return 0;
    }
    face_sequence_v5_runtime_init();
    assert(reads == 1);
    mapper_input_s mapped = {0};
    tick(0, 1, MACRO_V5_MODE_WII_NUNCHUK, true, 0, &mapped);
    tick(0, 1, MACRO_V5_MODE_WII_NUNCHUK, true, 1000, &mapped);
    mapped.presses[WII_CODE_A] = true;
    tick(0, 1, MACRO_V5_MODE_WII_NUNCHUK, true, 2000, &mapped);
    assert(!mapped.presses[WII_CODE_A] && mapped.presses[WII_CODE_B]);
    memset(&mapped, 0, sizeof(mapped));
    tick(0, 1, MACRO_V5_MODE_WII_NUNCHUK, false, 3000, &mapped);
    mapped.presses[WII_CODE_A] = true;
    tick(0, 1, MACRO_V5_MODE_WII_NUNCHUK, true, 4000, &mapped);
    assert(mapped.presses[WII_CODE_A] && !mapped.presses[WII_CODE_B]);

    memset(&mapped, 0, sizeof(mapped));
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 5000, &mapped);
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 6000, &mapped);
    mapped.presses[SWITCH_CODE_A] = true;
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 7000, &mapped);
    assert(!mapped.presses[SWITCH_CODE_A] && mapped.presses[SWITCH_CODE_B]);
    // An unsupported mode cannot mutate output or the active player's state.
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[SWITCH_CODE_A] = true;
    tick(1, 2, 0, true, 8000, &mapped);
    assert(mapped.presses[SWITCH_CODE_A] && !mapped.presses[SWITCH_CODE_B]);
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 8500, &mapped);
    assert(mapped.presses[SWITCH_CODE_A] && !mapped.presses[SWITCH_CODE_B]);

    // A settings-triggered mapper reinit must not replace the live bank while
    // either report core may be reading it. V5 saves require a reboot.
    stored_len = 0;
    face_sequence_v5_runtime_init();
    assert(reads == 1);
    memset(&mapped, 0, sizeof(mapped));
    tick(1, 2, MACRO_V5_MODE_SWPRO, false, 9000, &mapped);
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 10000, &mapped);
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 11000, &mapped);
    mapped.presses[SWITCH_CODE_A] = true;
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 12000, &mapped);
    assert(!mapped.presses[SWITCH_CODE_A] && mapped.presses[SWITCH_CODE_B]);
    handoff = PROFILES_HOST_HANDOFF_PENDING;
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[SWITCH_CODE_A] = true;
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 13000, &mapped);
    assert(mapped.presses[SWITCH_CODE_A] && !mapped.presses[SWITCH_CODE_B]);
    handoff = PROFILES_HOST_HANDOFF_READY;
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 14000, &mapped);
    assert(mapped.presses[SWITCH_CODE_A] && !mapped.presses[SWITCH_CODE_B]);
    memset(&mapped, 0, sizeof(mapped));
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 15000, &mapped);
    mapped.presses[SWITCH_CODE_A] = true;
    tick(1, 2, MACRO_V5_MODE_SWPRO, true, 16000, &mapped);
    assert(!mapped.presses[SWITCH_CODE_A] && mapped.presses[SWITCH_CODE_B]);
    return 0;
}
