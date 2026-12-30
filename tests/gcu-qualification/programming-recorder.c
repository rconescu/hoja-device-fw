#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "input/programming_recorder.h"

int main(void)
{
    programming_recorder_s recorder = {0};
    assert(!programming_recorder_start(&recorder, 0, 0, 0));
    assert(!programming_recorder_start(&recorder, 1, 10, 0));
    assert(programming_recorder_start(&recorder, 1, 8, 0));
    assert(recorder.sequence.reserved == FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT);
    assert(recorder.sequence.trigger_mask == 8);
    assert(programming_recorder_start(&recorder, 1, 9, 0));
    assert(recorder.sequence.trigger_mask == 9);
    assert(programming_recorder_start(&recorder, 1, 0, 1000));
    assert(programming_recorder_sample(&recorder, 1, 0, 2000, false));
    assert(programming_recorder_sample(&recorder, 1, 2, 102000, false));
    assert(programming_recorder_sample(&recorder, 1, 2, 103000, false));
    assert(programming_recorder_sample(&recorder, 1, 1u << 8, 202000, false));
    assert(programming_recorder_sample(&recorder, 1, 0, 282000, true));
    assert(!recorder.active && recorder.sequence.count == 3);
    assert(recorder.sequence.steps[0].duration_ms == 100);
    assert(recorder.sequence.steps[1].face_mask == 2);
    assert(recorder.sequence.steps[2].reserved == 1);
    assert(face_sequence_valid(&recorder.sequence, 1));

    assert(programming_recorder_start(&recorder, 1, 4, 1000));
    assert(recorder.sequence.reserved == FACE_SEQUENCE_BUTTON_TRIGGER_FORMAT);
    assert(recorder.sequence.trigger_mask == 4);
    assert(programming_recorder_sample(&recorder, 1, 0, 2000, false));
    assert(programming_recorder_sample(&recorder, 1, 2, 102000, false));
    assert(programming_recorder_sample(&recorder, 1, 0, 202000, true));
    assert(face_sequence_valid(&recorder.sequence, 1));

    assert(programming_recorder_start(&recorder, 1, 3, 0));
    assert(programming_recorder_sample(&recorder, 1, 0, 0, false));
    assert(!programming_recorder_sample(&recorder, 1, 0, 501000, true));
    assert(!recorder.active && !recorder.sequence.count);
    assert(programming_recorder_start(&recorder, 1, 0, 0));
    assert(!programming_recorder_sample(&recorder, 1, 0, 1000, true));
    assert(!recorder.active);
    assert(programming_recorder_start(&recorder, 1, 0, UINT32_MAX - 100000));
    assert(programming_recorder_sample(&recorder, 1, 4, UINT32_MAX - 90000, false));
    assert(programming_recorder_sample(&recorder, 1, 0, 90000, true));
    assert(recorder.sequence.count == 1 && recorder.sequence.steps[0].duration_ms == 180);
    assert(programming_recorder_start(&recorder, 1, 0, 0));
    assert(!programming_recorder_sample(&recorder, 1, 0x1000, 0, false));
    assert(!recorder.active);
    assert(programming_recorder_start(&recorder, 1, 0, 0));
    assert(programming_recorder_sample(&recorder, 1, 0, 0, false));
    assert(!programming_recorder_sample(&recorder, 1, 0, 2000001, true));
    assert(!recorder.active);
    puts("PASS bounded V3/V4 recorder, cancellation and wrap");
    return 0;
}
