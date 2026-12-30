#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <string.h>
#include "v5_candidate.h"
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

int main(void)
{
    assert(MACRO_V5_MAX_BYTES < RECORD_HAL_PAYLOAD_MAX_LEN);
    macro_v5_mode_policy_s policy = {0};
    policy.digital[MACRO_V5_MODE_WII_NUNCHUK - 1] = (UINT64_C(1) << INPUT_CODE_SOUTH) |
                        (UINT64_C(1) << INPUT_CODE_EAST) |
                        (UINT64_C(1) << INPUT_CODE_UP) |
                        (UINT64_C(1) << INPUT_CODE_DOWN);
    policy.analog[MACRO_V5_MODE_WII_NUNCHUK - 1] = UINT64_C(1) << INPUT_CODE_LX_RIGHT;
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
    entry->steps[1].analog_code = INPUT_CODE_LX_RIGHT;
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
    entry->steps[0].digital_mask = UINT64_C(1) << INPUT_CODE_HOME;
    policy.digital[MACRO_V5_MODE_WII_NUNCHUK - 1] |= UINT64_C(1) << INPUT_CODE_HOME;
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
    full.count = MACRO_V5_ASSIGNMENTS;
    for (unsigned i = 0; i < full.count; ++i) {
        full.entries[i] = migrated.entries[0];
        full.entries[i].mode = (uint8_t)(i + 1);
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
           mapped.inputs[INPUT_CODE_LX_RIGHT] == 2048 &&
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
