#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "input/programming_turbo_edit.h"

int main(void)
{
    turbo_profile_s profiles[TURBO_PROFILE_COUNT] = {0};
    assert(!programming_turbo_edit(profiles, 0, PROGRAMMING_TURBO_TOGGLE_FACE, 0));
    assert(!programming_turbo_edit(profiles, 4, PROGRAMMING_TURBO_TOGGLE_FACE, 0));
    assert(!programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_TOGGLE_FACE, 4));
    assert(!programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_RATE_FASTER, 0));
    assert(programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_TOGGLE_FACE, 0));
    assert(profiles[1].face_mask == 1 && profiles[1].period_ms == 100 &&
           profiles[1].duty_percent == 50);
    assert(programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_TOGGLE_FACE, 2));
    assert(profiles[1].face_mask == 5);
    for (int i = 0; i < 3; ++i)
        assert(programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_RATE_FASTER, 0));
    assert(profiles[1].period_ms == 40);
    assert(!programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_RATE_FASTER, 0));
    for (int i = 0; i < 11; ++i)
        assert(programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_RATE_SLOWER, 0));
    assert(profiles[1].period_ms == 250);
    assert(!programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_RATE_SLOWER, 0));
    assert(programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_TOGGLE_STYLE, 0));
    assert(profiles[1].face_mask == (5u | TURBO_TOGGLE_MODE));
    assert(programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_TOGGLE_FACE, 0));
    assert(programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_TOGGLE_FACE, 2));
    assert(!profiles[1].face_mask && !profiles[1].period_ms && !profiles[1].duty_percent);
    assert(!programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_CLEAR, 0));
    assert(programming_turbo_edit(profiles, 2, PROGRAMMING_TURBO_TOGGLE_FACE, 3));
    assert(programming_turbo_edit(profiles, 2, PROGRAMMING_TURBO_CLEAR, 0));
    assert(!programming_turbo_edit(profiles, 2, (programming_turbo_action_t)99, 0));
    profiles[3].face_mask = TURBO_TOGGLE_MODE; // Unsupported record blocks all writes.
    turbo_profile_s original[TURBO_PROFILE_COUNT];
    memcpy(original, profiles, sizeof(original));
    assert(!programming_turbo_edit(profiles, 1, PROGRAMMING_TURBO_TOGGLE_FACE, 0));
    assert(memcmp(original, profiles, sizeof(original)) == 0);
    puts("PASS bounded transactional turbo edit model");
    return 0;
}
