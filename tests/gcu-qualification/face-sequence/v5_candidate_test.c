#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <string.h>
#include "input/face_sequence_v5.h"
#include "hal/record_hal.h"

static uint32_t random_state = 0x832147a5u;
static uint32_t next_random(void)
{
    random_state ^= random_state << 13;
    random_state ^= random_state >> 17;
    random_state ^= random_state << 5;
    return random_state;
}

static void unused_steps(macro_v5_assignment_s *entry)
{
    for (unsigned i = 0; i < FACE_SEQUENCE_MAX_STEPS; ++i)
        entry->steps[i].analog_code = 0xff;
}

static void report_format_guard_tests(void)
{
    // Every mode has a different serializer code space. Even an overbroad
    // caller policy must not admit its system controls as triggers or outputs.
    const uint8_t system_codes[MACRO_V5_MODES] = {
        SWITCH_CODE_HOME, XINPUT_CODE_GUIDE, GAMECUBE_CODE_START,
        GAMECUBE_CODE_START, N64_CODE_START, SNES_CODE_START,
        SINPUT_CODE_GUIDE, WII_CODE_HOME, WII_CODE_CC_HOME,
        WII_CODE_HOME
    };
    const uint8_t up_codes[MACRO_V5_MODES] = {
        SWITCH_CODE_UP, XINPUT_CODE_UP, GAMECUBE_CODE_UP,
        GAMECUBE_CODE_UP, N64_CODE_UP, SNES_CODE_UP,
        SINPUT_CODE_UP, WII_CODE_UP, WII_CODE_CC_UP,
        WII_CODE_UP
    };
    const uint8_t down_codes[MACRO_V5_MODES] = {
        SWITCH_CODE_DOWN, XINPUT_CODE_DOWN, GAMECUBE_CODE_DOWN,
        GAMECUBE_CODE_DOWN, N64_CODE_DOWN, SNES_CODE_DOWN,
        SINPUT_CODE_DOWN, WII_CODE_DOWN, WII_CODE_CC_DOWN,
        WII_CODE_DOWN
    };
    macro_v5_mode_policy_s policy = {0};
    macro_v5_record_s record = {.count = 1};
    macro_v5_assignment_s *entry = &record.entries[0];
    entry->profile = 1;
    entry->trigger_code = 0;
    entry->count = 1;
    unused_steps(entry);
    entry->steps[0].duration_ms = 100;
    uint8_t wire[MACRO_V5_MAX_BYTES];
    size_t written = 0;
    for (uint8_t mode = 1; mode <= MACRO_V5_MODES; ++mode) {
        entry->mode = mode;
        policy.digital[mode - 1] = UINT64_MAX;
        policy.analog[mode - 1] = UINT64_MAX;
        entry->steps[0].digital_mask = UINT64_C(1) << 1; // Ordinary B/East.
        assert(macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->steps[0].digital_mask = UINT64_C(1) << system_codes[mode - 1];
        assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->steps[0].digital_mask = 0;
        entry->steps[0].analog_code = system_codes[mode - 1];
        entry->steps[0].analog_value = 100;
        assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->steps[0].analog_code = 1; // Digital-only in every mode.
        assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->steps[0].analog_code = 0xff;
        entry->steps[0].analog_value = 0;
        entry->trigger_code = system_codes[mode - 1];
        assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->trigger_code = 0;
        entry->steps[0].digital_mask = (UINT64_C(1) << up_codes[mode - 1]) |
                                       (UINT64_C(1) << down_codes[mode - 1]);
        assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->steps[0].digital_mask = 0;
        entry->trigger_code = 63;
        assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->trigger_code = 0;
        entry->steps[0].analog_code = 63;
        assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
        entry->steps[0].analog_code = 0xff;
    }
    // Wii output indices extend beyond the physical INPUT_CODE_MAX enum.
    // Playback must emit them and observe other high-index input for cancel.
    _Static_assert((int)WII_CODE_CC_RY_DOWN >= (int)INPUT_CODE_MAX &&
                   (int)WII_CODE_POINTER_RIGHT >= (int)INPUT_CODE_MAX,
                   "update high-index Wii playback test");
    entry->mode = MACRO_V5_MODE_WII_CLASSIC;
    policy.digital[entry->mode - 1] &= ~(UINT64_C(1) << WII_CODE_CC_RY_DOWN);
    entry->steps[0].digital_mask = 0;
    entry->steps[0].analog_code = WII_CODE_CC_RY_DOWN;
    entry->steps[0].analog_value = 1024;
    assert(macro_v5_encode(&record, &policy, wire, sizeof(wire), &written));
    macro_v5_player_s player = {0};
    assert(macro_v5_player_configure(&player, entry, &policy));
    mapper_input_s mapped = {0};
    macro_v5_player_tick(&player, 1, entry->mode, true, 0, &mapped);
    mapped.presses[0] = true;
    macro_v5_player_tick(&player, 1, entry->mode, true, 1000, &mapped);
    assert(mapped.inputs[WII_CODE_CC_RY_DOWN] == 1024);
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[0] = true;
    mapped.inputs[WII_CODE_POINTER_RIGHT] = 2000;
    macro_v5_player_tick(&player, 1, entry->mode, true, 2000, &mapped);
    assert(mapped.inputs[WII_CODE_CC_RY_DOWN] == 0 &&
           mapped.inputs[WII_CODE_POINTER_RIGHT] == 2000);
}

static void mode_and_legacy_collision_tests(void)
{
    const core_reportformat_t formats[] = {
        CORE_REPORTFORMAT_SWPRO, CORE_REPORTFORMAT_XINPUT,
        CORE_REPORTFORMAT_SLIPPI, CORE_REPORTFORMAT_GAMECUBE,
        CORE_REPORTFORMAT_N64, CORE_REPORTFORMAT_SNES,
        CORE_REPORTFORMAT_SINPUT,
    };
    for (unsigned i = 0; i < sizeof(formats) / sizeof(formats[0]); ++i)
        assert(macro_v5_mode_for_report(formats[i], WII_PROFILE_NUNCHUK) == i + 1);
    for (unsigned i = 0; i < WII_PROFILE_MAX; ++i)
        assert(macro_v5_mode_for_report(CORE_REPORTFORMAT_WII,
                   (mapper_wii_profile_t)i) == MACRO_V5_MODE_WII_NUNCHUK + i);
    assert(macro_v5_mode_for_report(CORE_REPORTFORMAT_WII, WII_PROFILE_MAX) == 0);
    assert(macro_v5_mode_for_report(CORE_REPORTFORMAT_UNDEFINED,
               WII_PROFILE_NUNCHUK) == 0);

    macro_v5_record_s record = {.count = 1};
    record.legacy[1].trigger_mask = 9; // Valid old A+Y chord.
    record.legacy[1].count = 1;
    record.legacy[1].steps[0].face_mask = 1;
    record.legacy[1].steps[0].duration_ms = 100;
    macro_v5_assignment_s *entry = &record.entries[0];
    entry->profile = 1;
    entry->mode = MACRO_V5_MODE_WII_NUNCHUK;
    entry->trigger_code = WII_CODE_A;
    entry->count = 1;
    unused_steps(entry);
    entry->steps[0].digital_mask = UINT64_C(1) << WII_CODE_B;
    entry->steps[0].duration_ms = 100;
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    uint8_t wire[MACRO_V5_MAX_BYTES];
    size_t length = 0;
    assert(macro_v5_encode(&record, &policy, wire, sizeof(wire), &length));
    macro_v5_record_s readback = {0};
    assert(macro_v5_decode(wire, length, &policy, &readback));
    // The same profile's V4 rule runs in all common-slot modes. V5 may not
    // compete there, even if its individual trigger differs from the chord.
    entry->mode = MACRO_V5_MODE_SWPRO;
    assert(!macro_v5_encode(&record, &policy, wire, sizeof(wire), &length));
    wire[MACRO_V5_HEADER_BYTES + 1] = MACRO_V5_MODE_SWPRO;
    assert(!macro_v5_decode(wire, length, &policy, &readback));
    face_sequence_s legacy[4] = {0};
    assert(!macro_v5_read_legacy(wire, length, &policy, legacy));
    assert(legacy[1].count == 0);
}

static void default_policy_tests(void)
{
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    const uint8_t max_codes[MACRO_V5_MODES] = {
        SWITCH_CODE_MAX, XINPUT_CODE_MAX, GAMECUBE_CODE_MAX,
        GAMECUBE_CODE_MAX, N64_CODE_MAX, SNES_CODE_MAX,
        SINPUT_CODE_MAX, WII_CODE_MAX, WII_CODE_MAX, WII_CODE_MAX
    };
    const uint8_t protected_codes[MACRO_V5_MODES] = {
        SWITCH_CODE_HOME, XINPUT_CODE_GUIDE, GAMECUBE_CODE_START,
        GAMECUBE_CODE_START, N64_CODE_START, SNES_CODE_START,
        SINPUT_CODE_GUIDE, WII_CODE_HOME, WII_CODE_CC_HOME,
        WII_CODE_HOME
    };
    for (unsigned i = 0; i < MACRO_V5_MODES; ++i) {
        assert(policy.digital[i] != 0);
        assert((policy.digital[i] >> max_codes[i]) == 0);
        assert((policy.analog[i] >> max_codes[i]) == 0);
        assert(!(policy.digital[i] & (UINT64_C(1) << protected_codes[i])));
        assert(!(policy.analog[i] & (UINT64_C(1) << protected_codes[i])));
        assert(!(policy.digital[i] & policy.analog[i]));
    }
    assert(policy.analog[MACRO_V5_MODE_WII_CLASSIC - 1] &
           (UINT64_C(1) << WII_CODE_CC_RY_DOWN));
    assert(!(policy.digital[MACRO_V5_MODE_WII_NUNCHUK - 1] &
             (UINT64_C(1) << WII_CODE_CC_A)));
    assert(!(policy.analog[MACRO_V5_MODE_WII_SIDEWAYS - 1] &
             (UINT64_C(1) << WII_CODE_NUNCHUK_X_RIGHT)));
    macro_v5_mode_policy_s overbroad = {0};
    overbroad.digital[MACRO_V5_MODE_WII_NUNCHUK - 1] = UINT64_MAX;
    overbroad.analog[MACRO_V5_MODE_WII_NUNCHUK - 1] = UINT64_MAX;
    macro_v5_record_s record = {.count = 1};
    macro_v5_assignment_s *entry = &record.entries[0];
    entry->profile = 1;
    entry->mode = MACRO_V5_MODE_WII_NUNCHUK;
    entry->trigger_code = WII_CODE_A;
    entry->count = 1;
    unused_steps(entry);
    entry->steps[0].duration_ms = 100;
    entry->steps[0].digital_mask = UINT64_C(1) << WII_CODE_CC_A;
    uint8_t wire[MACRO_V5_MAX_BYTES];
    size_t written = 0;
    assert(!macro_v5_encode(&record, &overbroad, wire, sizeof(wire), &written));
    entry->steps[0].digital_mask = 0;
    entry->steps[0].analog_code = WII_CODE_CC_LX_RIGHT;
    entry->steps[0].analog_value = 1024;
    assert(!macro_v5_encode(&record, &overbroad, wire, sizeof(wire), &written));
}

static void bank_tests(void)
{
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    macro_v5_record_s record = {.count = 2};
    for (unsigned i = 0; i < 2; ++i) {
        macro_v5_assignment_s *entry = &record.entries[i];
        entry->profile = 1;
        entry->mode = MACRO_V5_MODE_SWPRO;
        entry->trigger_code = i == 0 ? SWITCH_CODE_A : SWITCH_CODE_X;
        entry->count = 1;
        unused_steps(entry);
        entry->steps[0].digital_mask = UINT64_C(1) <<
            (i == 0 ? SWITCH_CODE_B : SWITCH_CODE_Y);
        entry->steps[0].duration_ms = 100;
    }
    macro_v5_bank_s bank = {0};
    assert(macro_v5_bank_configure(&bank, &record, &policy));
    macro_v5_bank_s preserved = bank;
    record.entries[1].count = 0;
    assert(!macro_v5_bank_configure(&bank, &record, &policy));
    assert(memcmp(&bank, &preserved, sizeof(bank)) == 0);
    record.entries[1].count = 1;
    mapper_input_s mapped = {0};
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 0, &mapped);
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 1000, &mapped);
    mapped.presses[SWITCH_CODE_A] = true;
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 2000, &mapped);
    assert(!mapped.presses[SWITCH_CODE_A] && mapped.presses[SWITCH_CODE_B]);
    // The other report core has its own arming state.
    mapped = (mapper_input_s){0};
    mapped.presses[SWITCH_CODE_A] = true;
    macro_v5_bank_tick(&bank, 1, 1, MACRO_V5_MODE_SWPRO, true, 2000, &mapped);
    assert(mapped.presses[SWITCH_CODE_A] && !mapped.presses[SWITCH_CODE_B]);
    mapped = (mapper_input_s){0};
    mapped.presses[SWITCH_CODE_A] = true;
    mapped.presses[SWITCH_CODE_X] = true;
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 3000, &mapped);
    assert(mapped.presses[SWITCH_CODE_A] && mapped.presses[SWITCH_CODE_X] &&
           !mapped.presses[SWITCH_CODE_B] && !mapped.presses[SWITCH_CODE_Y]);
    mapped = (mapper_input_s){0};
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 4000, &mapped);
    mapped.presses[SWITCH_CODE_X] = true;
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 5000, &mapped);
    assert(!mapped.presses[SWITCH_CODE_X] && mapped.presses[SWITCH_CODE_Y]);
    mapped = (mapper_input_s){0};
    mapped.presses[SWITCH_CODE_X] = true;
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, false, 6000, &mapped);
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 7000, &mapped);
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 8000, &mapped);
    assert(mapped.presses[SWITCH_CODE_X] && !mapped.presses[SWITCH_CODE_Y]);
    mapped = (mapper_input_s){0};
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 9000, &mapped);
    mapped.presses[SWITCH_CODE_X] = true;
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 10000, &mapped);
    assert(mapped.presses[SWITCH_CODE_Y]);
    mapped = (mapper_input_s){0};
    macro_v5_bank_tick(&bank, 0, 2, MACRO_V5_MODE_SWPRO, true, 11000, &mapped);
    mapped.presses[SWITCH_CODE_X] = true;
    macro_v5_bank_tick(&bank, 0, 1, MACRO_V5_MODE_SWPRO, true, 12000, &mapped);
    assert(mapped.presses[SWITCH_CODE_X] && !mapped.presses[SWITCH_CODE_Y]);
}

int main(void)
{
    report_format_guard_tests();
    mode_and_legacy_collision_tests();
    default_policy_tests();
    bank_tests();
    assert(MACRO_V5_MAX_BYTES < RECORD_HAL_PAYLOAD_MAX_LEN);
    macro_v5_mode_policy_s policy = {0};
    policy.digital[MACRO_V5_MODE_WII_NUNCHUK - 1] = (UINT64_C(1) << INPUT_CODE_SOUTH) |
                        (UINT64_C(1) << INPUT_CODE_EAST) |
                        (UINT64_C(1) << INPUT_CODE_UP) |
                        (UINT64_C(1) << INPUT_CODE_DOWN);
    policy.analog[MACRO_V5_MODE_WII_NUNCHUK - 1] = UINT64_C(1) << WII_CODE_NUNCHUK_X_RIGHT;
    macro_v5_record_s original = {0};
    original.legacy[1].reserved = FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT;
    original.legacy[1].trigger_mask = 0;
    original.legacy[1].count = 1;
    original.legacy[1].steps[0].face_mask = 1;
    original.legacy[1].steps[0].duration_ms = 100;
    uint8_t wire[MACRO_V5_MAX_BYTES + 1];
    size_t size = 0;
    assert(macro_v5_encode(&original, &policy, wire, sizeof(wire), &size));
    assert(size == MACRO_V5_HEADER_BYTES && wire[4] == 5);

    // V5 retains the old profile payload at offsets 8..151. Source migration
    // reads an old record into SRAM; it does not write new flash.
    uint8_t old[152];
    memcpy(old, wire, sizeof(old));
    macro_v5_record_s migrated = {0};
    for (unsigned version = 1; version <= 4; ++version) {
        old[4] = (uint8_t)version;
        memcpy(old + 8 + 36, wire + 8 + 36, 36);
        old[8 + 36] = version <= 2 ? 3 : version == 3 ? 1 : 0;
        old[8 + 36 + 2] = version == 1 ? 0 : (uint8_t)version;
        assert(macro_v5_decode(old, sizeof(old), &policy, &migrated));
        assert(migrated.count == 0 && migrated.legacy[1].count == 1 &&
               migrated.legacy[1].steps[0].duration_ms == 100 &&
               migrated.legacy[1].steps[0].face_mask == 1);
    }
    old[4] = 6;
    macro_v5_record_s unchanged = migrated;
    assert(!macro_v5_decode(old, sizeof(old), &policy, &migrated));
    assert(memcmp(&migrated, &unchanged, sizeof(migrated)) == 0);
    old[4] = 4;
    old[8 + 36 + 2] = 0xff; // Corrupt legacy format version.
    assert(!macro_v5_decode(old, sizeof(old), &policy, &migrated));
    old[8 + 36 + 2] = 4;

    migrated.count = 1;
    macro_v5_assignment_s *entry = &migrated.entries[0];
    entry->profile = 1;
    entry->mode = MACRO_V5_MODE_WII_NUNCHUK; // Candidate, not a live policy.
    entry->trigger_code = INPUT_CODE_SOUTH;
    entry->count = 2;
    unused_steps(entry);
    entry->steps[0].digital_mask = UINT64_C(1) << INPUT_CODE_EAST;
    entry->steps[0].duration_ms = 100;
    entry->steps[1].analog_code = WII_CODE_NUNCHUK_X_RIGHT;
    entry->steps[1].analog_value = 2048;
    entry->steps[1].duration_ms = 120;
    assert(macro_v5_encode(&migrated, &policy, wire, sizeof(wire), &size));
    assert(memcmp(wire + 8, old + 8, 4 * 36) == 0);
    size_t untouched_size = 777;
    uint8_t undersized[MACRO_V5_HEADER_BYTES] = {0};
    assert(!macro_v5_encode(&migrated, &policy, undersized,
                            sizeof(undersized), &untouched_size));
    assert(untouched_size == 777 && undersized[0] == 0);
    assert(size == MACRO_V5_HEADER_BYTES + MACRO_V5_ENTRY_BYTES);
    macro_v5_record_s roundtrip = {0};
    assert(macro_v5_decode(wire, size, &policy, &roundtrip));
    assert(roundtrip.entries[0].steps[1].analog_value == 2048);
    assert(roundtrip.legacy[1].steps[0].face_mask == 1);
    assert(!macro_v5_decode(wire, size - 1, &policy, &roundtrip));
    assert(!macro_v5_decode(wire, size + 1, &policy, &roundtrip));
    wire[152] = MACRO_V5_ASSIGNMENTS + 1;
    assert(!macro_v5_decode(wire, size, &policy, &roundtrip));
    wire[152] = 1;
    wire[153] = 1;
    assert(!macro_v5_decode(wire, size, &policy, &roundtrip));
    wire[153] = 0;

    migrated.count = 2;
    migrated.entries[1] = migrated.entries[0];
    assert(!macro_v5_encode(&migrated, &policy, wire, sizeof(wire), &size));
    migrated.count = 1;
    entry->steps[0].digital_mask = UINT64_C(1) << WII_CODE_HOME;
    policy.digital[MACRO_V5_MODE_WII_NUNCHUK - 1] |= UINT64_C(1) << WII_CODE_HOME;
    assert(!macro_v5_encode(&migrated, &policy, wire, sizeof(wire), &size));
    entry->steps[0].digital_mask = (UINT64_C(1) << INPUT_CODE_UP) |
                                    (UINT64_C(1) << INPUT_CODE_DOWN);
    assert(!macro_v5_encode(&migrated, &policy, wire, sizeof(wire), &size));
    entry->steps[0].digital_mask = UINT64_C(1) << INPUT_CODE_EAST;
    entry->steps[1].analog_value = 4096;
    assert(!macro_v5_encode(&migrated, &policy, wire, sizeof(wire), &size));
    entry->steps[1].analog_value = 2048;
    assert(macro_v5_encode(&migrated, &policy, wire, sizeof(wire), &size));
    uint8_t canonical[MACRO_V5_MAX_BYTES];
    memcpy(canonical, wire, size);
    macro_v5_record_s full = migrated;
    full.legacy[1] = (face_sequence_s){0}; // V5 owns common-slot modes here.
    full.count = MACRO_V5_ASSIGNMENTS;
    for (unsigned i = 0; i < full.count; ++i) {
        full.entries[i] = migrated.entries[0];
        full.entries[i].mode = (uint8_t)(i + 1);
        full.entries[i].steps[1].analog_code = 0xff;
        full.entries[i].steps[1].analog_value = 0;
        policy.digital[i] = policy.digital[MACRO_V5_MODE_WII_NUNCHUK - 1];
        policy.analog[i] = policy.analog[MACRO_V5_MODE_WII_NUNCHUK - 1];
    }
    assert(macro_v5_encode(&full, &policy, wire, sizeof(wire), &size));
    assert(size == MACRO_V5_MAX_BYTES);
    assert(macro_v5_decode(wire, size, &policy, &roundtrip));
    assert(roundtrip.count == MACRO_V5_ASSIGNMENTS);
    full.entries[7].mode = MACRO_V5_MODE_WII_SIDEWAYS;
    policy.digital[MACRO_V5_MODE_WII_SIDEWAYS - 1] =
        policy.digital[MACRO_V5_MODE_WII_NUNCHUK - 1];
    policy.analog[MACRO_V5_MODE_WII_SIDEWAYS - 1] =
        policy.analog[MACRO_V5_MODE_WII_NUNCHUK - 1];
    assert(macro_v5_encode(&full, &policy, wire, sizeof(wire), &size));
    assert(macro_v5_decode(wire, size, &policy, &roundtrip) &&
           roundtrip.entries[7].mode == MACRO_V5_MODE_WII_SIDEWAYS);
    full.count++;
    assert(!macro_v5_encode(&full, &policy, wire, sizeof(wire), &size));
    for (unsigned i = 0; i < 10000; ++i) {
        memcpy(wire, canonical, size);
        wire[next_random() % size] ^= (uint8_t)(1u << (next_random() % 8));
        macro_v5_record_s candidate;
        if (macro_v5_decode(wire, size, &policy, &candidate)) {
            uint8_t reencoded[MACRO_V5_MAX_BYTES];
            size_t actual = 0;
            assert(macro_v5_encode(&candidate, &policy, reencoded,
                                   sizeof(reencoded), &actual));
            assert(actual == size && memcmp(reencoded, wire, size) == 0);
        }
    }
    macro_v5_player_s player = {0};
    assert(macro_v5_player_configure(&player, &migrated.entries[0], &policy));
    mapper_input_s mapped = {0};
    const uint8_t wii = MACRO_V5_MODE_WII_NUNCHUK;
    macro_v5_player_tick(&player, 1, wii, true, 0, &mapped);
    mapped.presses[INPUT_CODE_SOUTH] = true;
    mapped.inputs[INPUT_CODE_SOUTH] = 4095;
    macro_v5_player_tick(&player, 1, wii, true, 1000, &mapped);
    assert(!mapped.presses[INPUT_CODE_SOUTH] && mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[INPUT_CODE_SOUTH] = true;
    mapped.inputs[INPUT_CODE_SOUTH] = 4095;
    macro_v5_player_tick(&player, 1, wii, true, 101000, &mapped);
    assert(!mapped.presses[INPUT_CODE_SOUTH] &&
           mapped.inputs[WII_CODE_NUNCHUK_X_RIGHT] == 2048 &&
           !mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[INPUT_CODE_SOUTH] = true;
    mapped.inputs[INPUT_CODE_SOUTH] = 4095;
    macro_v5_player_tick(&player, 1, wii, true, 221000, &mapped);
    assert(!mapped.presses[INPUT_CODE_SOUTH] && !mapped.presses[INPUT_CODE_EAST]);
    // A held trigger cannot restart the sequence until its release.
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[INPUT_CODE_SOUTH] = true;
    mapped.inputs[INPUT_CODE_SOUTH] = 4095;
    macro_v5_player_tick(&player, 1, wii, true, 222000, &mapped);
    assert(!mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    macro_v5_player_tick(&player, 1, wii, true, 223000, &mapped);
    mapped.presses[INPUT_CODE_SOUTH] = true;
    mapped.inputs[INPUT_CODE_SOUTH] = 4095;
    mapped.presses[INPUT_CODE_NORTH] = true;
    mapped.inputs[INPUT_CODE_NORTH] = 4095;
    macro_v5_player_tick(&player, 1, wii, true, 224000, &mapped);
    assert(mapped.presses[INPUT_CODE_SOUTH] && mapped.presses[INPUT_CODE_NORTH] &&
           !mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    macro_v5_player_tick(&player, 1, wii, true, 225000, &mapped);
    mapped.presses[INPUT_CODE_SOUTH] = true;
    mapped.inputs[INPUT_CODE_SOUTH] = 4095;
    macro_v5_player_tick(&player, 1, wii, true, 226000, &mapped);
    assert(mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[INPUT_CODE_SOUTH] = true;
    macro_v5_player_tick(&player, 1, wii, false, 227000, &mapped);
    assert(mapped.presses[INPUT_CODE_SOUTH] && !mapped.presses[INPUT_CODE_EAST]);
    macro_v5_player_tick(&player, 1, wii, true, 228000, &mapped);
    assert(!mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    macro_v5_player_tick(&player, 1, wii, true, 229000, &mapped);
    mapped.presses[INPUT_CODE_SOUTH] = true;
    macro_v5_player_tick(&player, 1, wii, true, 230000, &mapped);
    assert(mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[INPUT_CODE_SOUTH] = true;
    macro_v5_player_tick(&player, 2, wii, true, 231000, &mapped);
    assert(!mapped.presses[INPUT_CODE_EAST]);
    macro_v5_player_tick(&player, 1, wii, true, 232000, &mapped);
    assert(!mapped.presses[INPUT_CODE_EAST]);
    macro_v5_player_tick(&player, 1, MACRO_V5_MODE_WII_CLASSIC,
                         true, 232500, &mapped);
    assert(!mapped.presses[INPUT_CODE_EAST]);
    macro_v5_player_tick(&player, 1, wii, true, 232750, &mapped);
    assert(!mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    macro_v5_player_tick(&player, 1, wii, true, 233000, &mapped);
    mapped.presses[INPUT_CODE_SOUTH] = true;
    macro_v5_player_tick(&player, 1, wii, true, 234000, &mapped);
    assert(mapped.presses[INPUT_CODE_EAST]);
    memset(&mapped, 0, sizeof(mapped));
    mapped.presses[INPUT_CODE_SOUTH] = true;
    macro_v5_player_tick(&player, 1, wii, true, 233500, &mapped);
    assert(!mapped.presses[INPUT_CODE_EAST]);
    macro_v5_player_s rejected = {0};
    macro_v5_assignment_s invalid_assignment = migrated.entries[0];
    invalid_assignment.steps[0].digital_mask = UINT64_C(1) << INPUT_CODE_HOME;
    assert(!macro_v5_player_configure(&rejected, &invalid_assignment, &policy));
    assert(!rejected.configured);
    return 0;
}
