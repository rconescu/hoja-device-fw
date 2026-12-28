#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
clang -std=gnu11 -I library/HOJA-LIB-RP2040/include -x c -fsyntax-only - <<'C'
#include <stddef.h>
#include "settings_shared_types.h"

_Static_assert(CFG_BLOCK_ANALOG_VERSION == 0x13, "analog version changed");
_Static_assert(sizeof(analogConfig_s) == 1024, "analog block size changed");
_Static_assert(offsetof(analogConfig_s, l_deadzone) == 682, "left center moved");
_Static_assert(offsetof(analogConfig_s, r_deadzone) == 684, "right center moved");
_Static_assert(offsetof(analogConfig_s, l_deadzone_outer) == 688, "left edge moved");
_Static_assert(offsetof(analogConfig_s, r_deadzone_outer) == 690, "right edge moved");
_Static_assert(offsetof(analogConfig_s, l_exp_scaler) == 696, "left curve moved");
_Static_assert(offsetof(analogConfig_s, r_exp_scaler) == 697, "right curve moved");
_Static_assert(ANALOG_EXP_STORED_MIN == 1 && ANALOG_EXP_STORED_MAX == 251,
               "curve range changed");
_Static_assert(ANALOG_EXP_SENSITIVITY_OFFSET == 49, "curve offset changed");
C
echo 'PASS manufacturer analog deadzone and curve layout'
