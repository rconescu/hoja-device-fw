#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>

#include "cores/core_n64.h"
#include "input/face_automation_policy.h"
#include "input/mapper.h"

extern bool _core_n64_get_generated_report(core_report_s *out);

static mapper_input_s mapped;

mapper_input_s mapper_get_input(void) { return mapped; }
void dpad_translate_input(bool digital[4]) { (void)digital; }
int mapper_joystick_concat(int center, int neg, int pos)
{
    (void)neg;
    (void)pos;
    return center;
}

static core_n64_report_s serialize(void)
{
    core_report_s report = {0};
    assert(_core_n64_get_generated_report(&report));
    assert(report.reportformat == CORE_REPORTFORMAT_N64);
    assert(report.size == sizeof(core_n64_report_s));
    return *(const core_n64_report_s *)report.data;
}

int main(void)
{
    // N64 slots 0-3 have distinct C-pad semantics; no face automation is
    // allowed in this format even when another profile enables it.
    assert(!face_automation_supported(CORE_REPORTFORMAT_N64));
    mapped.presses[N64_CODE_A] = true;
    mapped.presses[N64_CODE_Z] = true;
    mapped.presses[N64_CODE_CUP] = true;
    mapped.presses[N64_CODE_START] = true;
    core_n64_report_s report = serialize();
    assert(report.button_a && !report.button_b && report.button_z &&
           report.button_start && report.cpad_up && !report.cpad_down);
    assert(report.stick_x == 0 && report.stick_y == 0);
    puts("PASS production N64 report preserves unautomated controls");
    return 0;
}
