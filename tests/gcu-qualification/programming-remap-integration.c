#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include "input/programming_mode.h"
#include "utilities/profiles.h"

static uint8_t active_profile = 2u;
static unsigned writes;
static uint8_t last_source, last_target;
static profiles_remap_result_t store_result = PROFILES_REMAP_SAVED;

uint8_t profiles_active_index(void) { return active_profile; }
profiles_remap_result_t profiles_programming_remap(uint8_t profile,
    uint8_t source, uint8_t target)
{
    assert(profile == active_profile);
    last_source = source;
    last_target = target;
    ++writes;
    return store_result;
}

static void sample(uint32_t time, int a, int b)
{
    mapper_input_s input = {0};
    if (a >= 0) input.presses[a] = true;
    if (b >= 0) input.presses[b] = true;
    programming_mode_sample(&input, time, true);
    if (programming_mode_active())
        for (unsigned i = 0; i < INPUT_CODE_MAX; ++i)
            assert(!input.presses[i]);
}

static void enter(uint32_t time)
{
    programming_mode_reset();
    sample(time, INPUT_CODE_START, INPUT_CODE_SELECT);
    sample(time + 3000000u, INPUT_CODE_START, INPUT_CODE_SELECT);
    assert(programming_mode_active());
    sample(time + 3000100u, -1, -1);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_ENTER);
}

static void choose_source(uint32_t time)
{
    sample(time, INPUT_CODE_SHARE, INPUT_CODE_SOUTH);
    assert(programming_mode_visual_state(NULL) == PROGRAMMING_VISUAL_REMAP);
    sample(time + 1000000u, INPUT_CODE_SHARE, INPUT_CODE_SOUTH);
    sample(time + 1000100u, -1, -1);
}

int main(void)
{
    enter(100u);
    choose_source(3000200u);
    sample(4200300u, INPUT_CODE_EAST, -1);
    assert(programming_mode_task());
    assert(writes == 1u && last_source == INPUT_CODE_SOUTH &&
           last_target == INPUT_CODE_EAST);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_SAVED);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_SAVED);
    assert(!programming_mode_task()); // No repeated flash write on held target.
    sample(4300300u, INPUT_CODE_EAST, -1);
    assert(!programming_mode_task());

    enter(5000000u);
    choose_source(8000200u);
    sample(9200300u, INPUT_CODE_HOME, -1); // Reserved target rejected.
    assert(!programming_mode_task() && writes == 1u);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_REJECTED);

    enter(10000000u);
    choose_source(13000200u);
    sample(14200300u, INPUT_CODE_EAST, -1);
    active_profile = 3u; // Cannot redirect a queued edit to another profile.
    assert(programming_mode_task());
    assert(writes == 1u);
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_REJECTED);
    active_profile = 2u;

    enter(15000000u);
    choose_source(18000200u);
    sample(19200300u, INPUT_CODE_SELECT, -1); // Explicit cancel.
    assert(!programming_mode_task() && writes == 1u);
    assert(programming_mode_take_visual_event() == PROGRAMMING_VISUAL_EVENT_CANCEL);

    enter(20000000u);
    choose_source(23000200u);
    sample(27000400u, -1, -1); // Target selection expires after 3 s.
    assert(!programming_mode_task() && writes == 1u);

    enter(28000000u);
    choose_source(31000200u);
    sample(32200300u, INPUT_CODE_EAST, -1);
    store_result = PROFILES_REMAP_STORAGE_FAILED;
    assert(programming_mode_task());
    assert(programming_mode_take_result() == PROGRAMMING_MODE_RESULT_STORAGE_FAILED);
    puts("PASS on-controller remap edges, reserved controls and storage failure");
    return 0;
}
