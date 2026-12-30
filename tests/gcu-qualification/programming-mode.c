#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include "input/programming_mode.h"
#include "utilities/profiles.h"

uint8_t profiles_active_index(void) { return 0; }
profiles_remap_result_t profiles_programming_remap(uint8_t profile,
    uint8_t source, uint8_t target)
{
    (void)profile; (void)source; (void)target;
    return PROFILES_REMAP_REJECTED;
}

static mapper_input_s sample(bool plus, bool minus, bool home, uint32_t now)
{
    mapper_input_s input = {0};
    input.presses[INPUT_CODE_START] = plus;
    input.presses[INPUT_CODE_SELECT] = minus;
    input.presses[INPUT_CODE_HOME] = home;
    input.inputs[INPUT_CODE_START] = plus ? 4095 : 0;
    input.inputs[INPUT_CODE_SELECT] = minus ? 4095 : 0;
    programming_mode_sample(&input, now, true);
    return input;
}

int main(void)
{
    programming_mode_reset();
    assert(!programming_mode_intercepts_config());
    mapper_input_s input = sample(true, false, false, 0);
    assert(programming_mode_intercepts_config());
    assert(input.presses[INPUT_CODE_START]); // Single Plus is unchanged.
    input = sample(true, true, false, 1000);
    assert(!input.presses[INPUT_CODE_START] && !input.presses[INPUT_CODE_SELECT]);
    input = sample(false, true, false, 3000);
    input = sample(false, false, false, 4000);
    assert(programming_mode_take_config_request());
    assert(!programming_mode_take_config_request()); // One legacy BLE request.
    input = sample(true, true, true, 5000);
    assert(input.presses[INPUT_CODE_HOME] && input.presses[INPUT_CODE_START] &&
           input.presses[INPUT_CODE_SELECT]); // Secure HOME chord is untouched.
    input = sample(false, false, false, 6000);
    input = sample(true, true, false, 7000);
    input = sample(true, true, false, 3007000);
    assert(programming_mode_active() && !input.presses[INPUT_CODE_START]);
    input = sample(true, true, false, 7007000);
    assert(programming_mode_active()); // Must release before a second exit hold.
    input = sample(false, false, true, 7008000);
    assert(!input.presses[INPUT_CODE_HOME] && programming_mode_active());
    input = sample(true, true, false, 7009000);
    input = sample(true, true, false, 10009000);
    assert(!programming_mode_active() && !input.presses[INPUT_CODE_START]);
    input = sample(false, false, false, 10010000);
    input = sample(true, false, false, 10011000);
    assert(input.presses[INPUT_CODE_START] && !programming_mode_take_config_request());
    input = sample(true, true, false, 10012000);
    input = sample(false, false, false, 10013000);
    input = sample(true, true, false, 10014000);
    programming_mode_sample(&input, 10015000, false);
    assert(!programming_mode_take_config_request() && !programming_mode_active() &&
           !programming_mode_intercepts_config());
    puts("PASS programming gesture and manufacturer BLE arbitration");
    return 0;
}
