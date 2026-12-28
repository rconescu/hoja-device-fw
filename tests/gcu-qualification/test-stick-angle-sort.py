#!/usr/bin/env python3
"""Exercise the production stick-slot sort and wedge lookup under sanitizers."""

from pathlib import Path
import os
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
SOURCE = Path(os.environ.get("GCU_STICK_SORT_SOURCE", str(
    ROOT / "library/HOJA-LIB-RP2040/src/input/stick_scaling.c")))


def function(source: str, signature: str) -> str:
    start = source.index(signature)
    opening = source.index("{", start)
    depth = 0
    for position in range(opening, len(source)):
        if source[position] == "{":
            depth += 1
        elif source[position] == "}":
            depth -= 1
            if depth == 0:
                return source[start : position + 1]
    raise ValueError(f"Unclosed production function: {signature}")


source = SOURCE.read_text()
production = "\n\n".join(
    function(source, name)
    for name in (
        "float _angle_normalize(float angle)",
        "bool _joy_find_bracketing_indices_fast(float in_angle",
        "int _compare_joyConfigSlot_by_angle(const void *a",
        "int _joy_validation_sort_and_count(joyConfigSlot_s config",
    )
)
fixture = r'''
#include <assert.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#define ADJUSTABLE_ANGLES 16
typedef struct __attribute__((packed)) {
    float in_angle, out_angle, deadzone, in_distance, out_distance;
    uint8_t enabled;
} joyConfigSlot_s;
_Static_assert(sizeof(joyConfigSlot_s) == 21, "Pinned slot size changed");
PRODUCTION
int main(void) {
    joyConfigSlot_s slots[ADJUSTABLE_ANGLES] = {0};
    // Deliberately cross two output spokes. The physical notch sequence is
    // 0, 90, 180, 270; sorting by out_angle incorrectly puts 180 before 90.
    slots[0] = (joyConfigSlot_s){.in_angle = 270, .out_angle = 270, .enabled = 1};
    slots[2] = (joyConfigSlot_s){.in_angle = 0, .out_angle = 0, .enabled = 1};
    slots[5] = (joyConfigSlot_s){.in_angle = 180, .out_angle = 90, .enabled = 1};
    slots[9] = (joyConfigSlot_s){.in_angle = 90, .out_angle = 180, .enabled = 1};
    assert(_joy_validation_sort_and_count(slots) == 4);
    assert(slots[0].in_angle == 0 && slots[0].out_angle == 0);
    assert(slots[1].in_angle == 90 && slots[1].out_angle == 180);
    assert(slots[2].in_angle == 180 && slots[2].out_angle == 90);
    assert(slots[3].in_angle == 270 && slots[3].out_angle == 270);
    int a = -1, b = -1;
    assert(_joy_find_bracketing_indices_fast(135, slots, 4, &a, &b));
    assert(a == 1 && b == 2); // Physical 90 to 180 degree wedge.
    assert(_joy_find_bracketing_indices_fast(315, slots, 4, &a, &b));
    assert(a == 3 && b == 0); // Wraparound wedge.
    for (int i = 4; i < ADJUSTABLE_ANGLES; i++) assert(!slots[i].enabled);
    return 0;
}
'''.replace("PRODUCTION", production)

with tempfile.TemporaryDirectory(prefix="gcu-stick-sort-") as temporary:
    target = Path(temporary) / "test.c"
    binary = Path(temporary) / "test"
    target.write_text(fixture)
    subprocess.run(
        ["clang", "-std=c11", "-g", "-O1", "-fsanitize=address,undefined", "-lm",
         str(target), "-o", str(binary)],
        check=True,
    )
    subprocess.run([str(binary)], check=True)
print("PASS production stick-slot sorting and wedge lookup")
