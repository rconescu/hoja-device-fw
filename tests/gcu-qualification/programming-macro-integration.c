#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "input/programming_mode.h"
#include "input/face_sequence_runtime.h"
#include "utilities/profiles.h"

static face_sequence_s stored[FACE_SEQUENCE_PROFILE_COUNT];
static uint8_t active_profile = 2;
static unsigned writes;
static bool fail_save;
static uint8_t mapped_output[10] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9};
static bool mapping_available = true;

uint8_t profiles_active_index(void) { return active_profile; }
profiles_remap_result_t profiles_programming_remap(uint8_t profile,
    uint8_t source, uint8_t target)
{
    (void)profile; (void)source; (void)target;
    return PROFILES_REMAP_REJECTED;
}
bool profiles_programming_macro_trigger(uint8_t profile, uint8_t source,
    uint8_t *output_bit)
{
    if (!mapping_available || profile != active_profile || source >= 10u)
        return false;
    *output_bit = mapped_output[source];
    return true;
}
bool face_sequence_runtime_get(face_sequence_s out[FACE_SEQUENCE_PROFILE_COUNT])
{
    memcpy(out, stored, sizeof(stored));
    return true;
}
bool face_sequence_runtime_save(const face_sequence_s in[FACE_SEQUENCE_PROFILE_COUNT])
{
    if (fail_save) return false;
    memcpy(stored, in, sizeof(stored));
    ++writes;
    return true;
}

static void sample(uint32_t time, int first, int second)
{
    mapper_input_s input = {0};
    if (first >= 0) input.presses[first] = true;
    if (second >= 0) input.presses[second] = true;
    programming_mode_sample(&input, time, true);
    if (programming_mode_active())
        for (unsigned i = 0; i < INPUT_CODE_MAX; ++i)
            assert(!input.presses[i]);
}

static void enter(uint32_t start)
{
    programming_mode_reset();
    uint8_t face = 0;
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_IDLE);
    assert(face == 0xffu);
    sample(start, INPUT_CODE_START, INPUT_CODE_SELECT);
    sample(start + 3000000u, INPUT_CODE_START, INPUT_CODE_SELECT);
    assert(programming_mode_active());
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_READY);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_ENTER);
    sample(start + 3000100u, -1, -1);
}

static void begin_record(uint32_t time)
{
    sample(time, INPUT_CODE_LB, INPUT_CODE_SOUTH);
    sample(time + 1000000u, INPUT_CODE_LB, INPUT_CODE_SOUTH);
    sample(time + 1000100u, -1, -1);
}

int main(void)
{
    enter(100u);
    begin_record(3000200u);
    uint8_t face = 0xffu;
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_RECORDING);
    assert(face == 0u);
    sample(4100300u, INPUT_CODE_EAST, -1);
    sample(4200300u, INPUT_CODE_LB, -1);
    sample(4300300u, INPUT_CODE_SHARE, -1);
    assert(programming_mode_task());
    assert(writes == 1 && stored[2].reserved == FACE_SEQUENCE_SINGLE_TRIGGER_FORMAT);
    assert(stored[2].trigger_mask == 1 && stored[2].count == 3);
    assert(stored[2].steps[0].duration_ms == 100);
    assert(stored[2].steps[1].face_mask == (1u << 1));
    assert(stored[2].steps[2].reserved == 1u);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_SAVED);
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_READY);
    assert(!programming_mode_task()); // No repeated flash wear.

    enter(5000000u);
    begin_record(8000200u);
    sample(9100300u, INPUT_CODE_EAST, -1);
    sample(9200300u, INPUT_CODE_SELECT, -1); // Cancel in SRAM.
    assert(!programming_mode_task() && writes == 1);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_CANCEL);

    active_profile = 0;
    enter(10000000u);
    begin_record(13000200u);
    sample(14100300u, INPUT_CODE_EAST, -1);
    sample(14200300u, INPUT_CODE_SHARE, -1);
    assert(!programming_mode_task() && writes == 1);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_REJECTED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_REJECTED);
    active_profile = 2;

    enter(15000000u);
    begin_record(18000200u);
    sample(19100300u, INPUT_CODE_EAST, -1);
    sample(19200300u, INPUT_CODE_SHARE, -1);
    active_profile = 3; // Queued result cannot migrate to another profile.
    assert(programming_mode_task());
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_REJECTED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_REJECTED);
    assert(writes == 1 && stored[3].count == 0);
    active_profile = 2;

    enter(20000000u);
    begin_record(23000200u);
    sample(24100300u, INPUT_CODE_EAST, -1);
    sample(24200300u, INPUT_CODE_SHARE, -1);
    fail_save = true;
    assert(programming_mode_task());
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_STORAGE_FAILED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_STORAGE_FAILED);
    assert(writes == 1);
    fail_save = false;

    enter(25000000u);
    sample(28000200u, INPUT_CODE_RB, INPUT_CODE_SOUTH);
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_CLEAR);
    sample(29000200u, INPUT_CODE_RB, INPUT_CODE_SOUTH);
    assert(programming_mode_task());
    assert(writes == 2 && stored[2].count == 0); // Clear same face assignment.
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_SAVED);
    sample(30000200u, INPUT_CODE_RB, INPUT_CODE_SOUTH);
    assert(!programming_mode_task() && writes == 2); // No repeated erase while held.
    sample(30000300u, -1, -1);

    active_profile = 0;
    enter(31000000u);
    sample(34000200u, INPUT_CODE_RB, INPUT_CODE_SOUTH);
    sample(35000200u, INPUT_CODE_RB, INPUT_CODE_SOUTH);
    assert(!programming_mode_task() && writes == 2);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_REJECTED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_REJECTED);
    active_profile = 2;
    enter(36000000u);
    sample(39000200u, INPUT_CODE_SHARE, INPUT_CODE_SOUTH);
    sample(40000200u, INPUT_CODE_SHARE, INPUT_CODE_SOUTH);
    sample(40000300u, -1, -1);
    sample(40100300u, INPUT_CODE_RB, INPUT_CODE_SOUTH);
    assert(!programming_mode_task() && writes == 2);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_REJECTED);
    // The same L + D-pad gesture stores a V4 trigger index, not a face mask.
    enter(42000000u);
    sample(45000200u, INPUT_CODE_LB, INPUT_CODE_UP);
    sample(46000200u, INPUT_CODE_LB, INPUT_CODE_UP);
    sample(46000300u, -1, -1);
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_RECORDING);
    assert(face == 0xffu); // No false face-button selection cue.
    sample(46100300u, INPUT_CODE_EAST, -1);
    sample(46200300u, INPUT_CODE_SHARE, -1);
    mapped_output[INPUT_CODE_UP] = 8; // Remapped physical Up now sends L.
    assert(programming_mode_task());
    assert(writes == 3 && stored[2].reserved == FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT);
    assert(stored[2].trigger_mask == 8 && face_sequence_valid(&stored[2], 2));
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    enter(47000000u);
    sample(50000200u, INPUT_CODE_RB, INPUT_CODE_UP);
    sample(51000200u, INPUT_CODE_RB, INPUT_CODE_UP);
    assert(programming_mode_task() && writes == 4 && stored[2].count == 0);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    enter(52000000u);
    begin_record(55000200u);
    sample(56100300u, INPUT_CODE_EAST, -1);
    sample(56200300u, INPUT_CODE_SHARE, -1);
    mapping_available = false; // Advanced or unknown route fails before write.
    assert(programming_mode_task() && writes == 4);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_REJECTED);
    mapping_available = true;
    mapped_output[INPUT_CODE_LB] = 8;
    mapped_output[INPUT_CODE_RB] = 9;
    enter(57000000u);
    sample(60000200u, INPUT_CODE_START, INPUT_CODE_LB);
    sample(61000200u, INPUT_CODE_START, INPUT_CODE_LB);
    sample(61000300u, -1, -1);
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_RECORDING);
    sample(61100300u, INPUT_CODE_EAST, -1);
    sample(61200300u, INPUT_CODE_SHARE, -1);
    assert(programming_mode_task() && writes == 5);
    assert(stored[2].reserved == FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT);
    assert(stored[2].trigger_mask == 8 && face_sequence_valid(&stored[2], 2));
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    enter(62000000u);
    sample(65000200u, INPUT_CODE_START, INPUT_CODE_RB);
    sample(66000200u, INPUT_CODE_START, INPUT_CODE_RB);
    sample(66000300u, -1, -1);
    sample(66100300u, INPUT_CODE_EAST, -1);
    sample(66200300u, INPUT_CODE_SHARE, -1);
    assert(programming_mode_task() && writes == 6);
    assert(stored[2].trigger_mask == 9 && face_sequence_valid(&stored[2], 2));
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    puts("PASS on-controller V3/V4 record, cancel, profile guard and storage failure");
    return 0;
}
