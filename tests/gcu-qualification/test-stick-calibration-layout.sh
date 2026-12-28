#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
clang -std=c11 -fsyntax-only -I "$root/library/HOJA-LIB-RP2040/include" -x c - <<'EOF'
#include <stddef.h>
#include "settings_shared_types.h"
_Static_assert(CFG_BLOCK_ANALOG == 2 && CFG_BLOCK_ANALOG_VERSION == 0x13,
               "analog command or version changed");
_Static_assert(ANALOG_CMD_CALIBRATE_START == 1 && ANALOG_CMD_CALIBRATE_STOP == 2,
               "stick calibration commands changed");
_Static_assert(sizeof(analogConfig_s) == 1024 && sizeof(joyConfigSlot_s) == 21,
               "analog layout changed");
_Static_assert(offsetof(analogConfig_s, joy_config_l) == 10 &&
               offsetof(analogConfig_s, joy_config_r) == 346,
               "stick slot arrays moved");
_Static_assert(offsetof(joyConfigSlot_s, in_distance) == 12 &&
               offsetof(joyConfigSlot_s, in_angle) == 0 &&
               offsetof(joyConfigSlot_s, out_angle) == 4 &&
               offsetof(joyConfigSlot_s, deadzone) == 8 &&
               offsetof(joyConfigSlot_s, enabled) == 20,
               "stick distance or enable fields moved");
_Static_assert(offsetof(analogConfig_s, l_exp_scaler) == 696 &&
               offsetof(analogConfig_s, r_exp_scaler) == 697 &&
               ANALOG_EXP_STORED_DEFAULT == 51,
               "stick response curve fields changed");
EOF
printf 'GCU stick calibration layout: pass\n'
