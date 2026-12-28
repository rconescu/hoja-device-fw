#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
clang -std=c11 -fsyntax-only -I "$root/library/HOJA-LIB-RP2040/include" -x c - <<'EOF'
#include <stddef.h>
#include "settings_shared_types.h"
#include "input_shared_types.h"
_Static_assert(CFG_BLOCK_INPUT_VERSION == 0x14, "input version changed");
_Static_assert(sizeof(inputConfigSlot_s) == 5, "input slot changed");
_Static_assert(offsetof(inputConfig_s, input_profile_switch) == 1, "Switch profile moved");
_Static_assert(offsetof(inputConfigSlot_s, output_code) == 4, "output code moved");
_Static_assert(INPUT_CODE_SOUTH == 0 && INPUT_CODE_EAST == 1 &&
               INPUT_CODE_WEST == 2 && INPUT_CODE_NORTH == 3,
               "physical face slot order changed");
_Static_assert(SWITCH_CODE_A == 0 && SWITCH_CODE_B == 1 &&
               SWITCH_CODE_X == 2 && SWITCH_CODE_Y == 3,
               "Switch face output codes changed");
EOF
printf 'GCU Switch face mapping layout: pass\n'
