#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "input/programming_mode.h"
#include "input/turbo_runtime.h"
#include "utilities/profiles.h"

static turbo_profile_s saved[TURBO_PROFILE_COUNT];
static uint8_t active_profile = 2;
static unsigned writes;
static bool storage_failure;

uint8_t profiles_active_index(void) { return active_profile; }
profiles_remap_result_t profiles_programming_remap(uint8_t profile,
    uint8_t source, uint8_t target)
{
    (void)profile; (void)source; (void)target;
    return PROFILES_REMAP_REJECTED;
}
bool turbo_runtime_get(turbo_profile_s out[TURBO_PROFILE_COUNT])
{
    memcpy(out, saved, sizeof(saved));
    return true;
}
bool turbo_runtime_save(const turbo_profile_s in[TURBO_PROFILE_COUNT])
{
    if (storage_failure) return false;
    memcpy(saved, in, sizeof(saved));
    ++writes;
    return true;
}

static void sample(uint32_t time, bool plus, bool minus, int code)
{
    mapper_input_s input = {0};
    input.presses[INPUT_CODE_START] = plus;
    input.presses[INPUT_CODE_SELECT] = minus;
    if (code >= 0) input.presses[code] = true;
    programming_mode_sample(&input, time, true);
    if (programming_mode_active())
        for (unsigned i = 0; i < INPUT_CODE_MAX; ++i)
            assert(!input.presses[i]); // No programming gesture leaks to gameplay.
}

int main(void)
{
    programming_mode_reset();
    sample(100, true, true, -1);
    sample(3000100, true, true, -1);
    assert(programming_mode_active());
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_ENTER);
    sample(3000200, false, false, -1); // Rearm only after release.
    sample(3000300, false, false, INPUT_CODE_SOUTH);
    uint8_t face = 0xffu;
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_TURBO);
    assert(face == 0u);
    sample(3000400, false, false, INPUT_CODE_SOUTH);
    sample(3000410, false, false, -1);
    sample(3000420, false, false, INPUT_CODE_EAST); // Slot is busy; no overwrite.
    assert(programming_mode_task());
    assert(writes == 1 && saved[2].face_mask == 1 && saved[2].period_ms == 100);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_TURBO_ENABLED);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_NONE);
    assert(!programming_mode_task()); // Holding face does not repeat or wear flash.
    sample(3000440, false, false, -1);
    sample(3000450, true, false, INPUT_CODE_EAST);
    assert(!programming_mode_task()); // Modifier plus face cannot edit.
    sample(3000500, false, false, -1);
    sample(3000600, false, false, INPUT_CODE_UP);
    assert(programming_mode_task());
    assert(writes == 2 && saved[2].period_ms == 80);
    sample(3000700, false, false, -1);
    sample(3000800, false, false, INPUT_CODE_SHARE);
    assert(programming_mode_task());
    assert(saved[2].face_mask == (1u | TURBO_TOGGLE_MODE));

    sample(3000850, false, false, -1);
    sample(3000860, false, false, INPUT_CODE_NORTH);
    active_profile = 3; // A host handoff cannot redirect a queued edit.
    assert(programming_mode_task());
    assert(writes == 3 && !saved[3].face_mask);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_REJECTED);

    active_profile = 0; // Automation-free profile must reject all edits.
    sample(3000900, false, false, -1);
    sample(3001000, false, false, INPUT_CODE_EAST);
    assert(programming_mode_task());
    assert(writes == 3 && !saved[0].face_mask);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_REJECTED);
    active_profile = 2;
    storage_failure = true;
    sample(3001100, false, false, -1);
    sample(3001150, false, false, INPUT_CODE_EAST);
    assert(programming_mode_task());
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_STORAGE_FAILED);
    assert(writes == 3 && saved[2].face_mask == (1u | TURBO_TOGGLE_MODE));
    storage_failure = false;
    sample(3001160, false, false, -1);
    sample(3001170, false, false, INPUT_CODE_SOUTH);
    assert(programming_mode_task());
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_TURBO_DISABLED);
    assert(writes == 4 && saved[2].face_mask == 0u);
    sample(3001180, false, false, -1);
    sample(3001200, true, true, -1);
    sample(6001200, true, true, -1);
    assert(!programming_mode_active());
    assert(programming_mode_visual_state(&face) == PROGRAMMING_VISUAL_IDLE);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_EXIT);
    sample(6001300, false, false, -1);
    assert(!programming_mode_task());
    puts("PASS on-controller turbo edges, settings-core save and profile-zero guard");
    return 0;
}
