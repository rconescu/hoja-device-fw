#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include "input/programming_chord.h"

int main(void)
{
    programming_chord_s state = {0};
    programming_chord_result_s result;
    result = programming_chord_step(&state, 0, true, false, false, true);
    assert(!result.suppress_chord && state.phase == PROGRAMMING_CHORD_IDLE);
    result = programming_chord_step(&state, 0, true, true, true, true);
    assert(!result.suppress_chord && state.phase == PROGRAMMING_CHORD_IDLE);
    result = programming_chord_step(&state, 100, true, true, false, true);
    assert(result.suppress_chord && !result.suppress_all);
    result = programming_chord_step(&state, 3000099, true, true, false, true);
    assert(result.event == PROGRAMMING_CHORD_NONE);
    result = programming_chord_step(&state, 3000100, true, true, false, true);
    assert(result.event == PROGRAMMING_CHORD_ENTER && result.suppress_all);
    result = programming_chord_step(&state, 4000000, true, true, false, true);
    assert(result.event == PROGRAMMING_CHORD_NONE && result.suppress_all &&
           state.phase == PROGRAMMING_CHORD_ACTIVE_RELEASE);
    result = programming_chord_step(&state, 7100000, true, true, false, true);
    assert(result.event == PROGRAMMING_CHORD_NONE &&
           state.phase == PROGRAMMING_CHORD_ACTIVE_RELEASE); // One long hold cannot exit.
    result = programming_chord_step(&state, 4100000, false, false, false, true);
    assert(result.suppress_all && state.phase == PROGRAMMING_CHORD_ACTIVE);
    result = programming_chord_step(&state, 4200000, true, true, false, true);
    assert(result.suppress_all && state.phase == PROGRAMMING_CHORD_EXITING);
    result = programming_chord_step(&state, 7200000, true, true, false, true);
    assert(result.event == PROGRAMMING_CHORD_EXIT && result.suppress_all);
    result = programming_chord_step(&state, 7201000, true, false, false, true);
    assert(result.suppress_chord && result.suppress_all &&
           state.phase == PROGRAMMING_CHORD_RELEASE);
    result = programming_chord_step(&state, 7202000, false, false, false, true);
    assert(result.suppress_chord && state.phase == PROGRAMMING_CHORD_IDLE);
    result = programming_chord_step(&state, 7203000, true, false, false, true);
    assert(!result.suppress_chord); // No stuck output after both release.

    programming_chord_reset(&state);
    result = programming_chord_step(&state, UINT32_MAX - 100, true, true, false, true);
    result = programming_chord_step(&state, 2999900, true, true, false, true);
    assert(result.event == PROGRAMMING_CHORD_ENTER); // Timer wrap.
    result = programming_chord_step(&state, 3000000, false, false, false, false);
    assert(state.phase == PROGRAMMING_CHORD_IDLE && !result.suppress_all);
    result = programming_chord_step(&state, 4000000, true, true, false, true);
    result = programming_chord_step(&state, 5000000, true, false, false, true);
    assert(state.phase == PROGRAMMING_CHORD_RELEASE && result.suppress_chord);
    result = programming_chord_step(&state, 8000000, true, true, false, true);
    assert(result.event == PROGRAMMING_CHORD_NONE); // Interrupted hold cannot resume.
    result = programming_chord_step(&state, 8001000, false, false, false, true);
    assert(result.event == PROGRAMMING_CHORD_CONFIG); // Short chord keeps HHL BLE access.
    result = programming_chord_step(&state, 9000000, true, true, false, true);
    result = programming_chord_step(&state, 9001000, true, false, false, true);
    result = programming_chord_step(&state, 9002000, false, false, true, true);
    assert(result.event == PROGRAMMING_CHORD_NONE); // Another control cancels the chord.
    puts("PASS Plus/Minus entry/exit, suppression and interruption");
    return 0;
}
