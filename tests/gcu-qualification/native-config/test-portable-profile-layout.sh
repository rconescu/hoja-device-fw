#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
clang -std=gnu11 -I library/HOJA-LIB-RP2040/include -x c -fsyntax-only - <<'C'
#include <stddef.h>
#include "settings_shared_types.h"

// HojaPortableProfilePreset deliberately copies only these schema-v1 fields.
_Static_assert(sizeof(joyConfigSlot_s) == 21, "stick calibration slot moved");
_Static_assert(offsetof(analogConfig_s, joy_config_l) == 10, "analog profile start moved");
_Static_assert(offsetof(analogConfig_s, l_deadzone) == 682, "analog tuning moved");
_Static_assert(offsetof(analogConfig_s, r_exp_scaler) == 697, "analog tuning end moved");
_Static_assert(offsetof(imuConfig_s, imu_disabled) == 13, "profile motion start moved");
_Static_assert(offsetof(imuConfig_s, imu_mode_disable_mask) == 20, "profile motion end moved");
_Static_assert(offsetof(hapticConfig_s, haptic_strength) == 1, "profile haptic start moved");
_Static_assert(offsetof(hapticConfig_s, haptic_triggers) == 2, "profile haptic end moved");
_Static_assert(offsetof(rgbConfig_s, rgb_mode) == 1, "RGB mode moved");
_Static_assert(offsetof(rgbConfig_s, rgb_colors) == 4, "RGB palette moved");
_Static_assert(offsetof(rgbConfig_s, rgb_brightness) == 132, "RGB brightness moved");
_Static_assert(offsetof(rgbConfig_s, rgb_idle_glow) == 134, "RGB idle glow moved");
_Static_assert(sizeof(rgbConfig_s) == 256 && sizeof(inputConfig_s) == 2048,
               "profile record sections moved");
_Static_assert(24 + 688 + 9 + 2 + 256 + 2048 == 3027, "profile record size moved");
_Static_assert(sizeof(inputConfigSlot_s) == 5, "portable mapping slot moved");
_Static_assert(offsetof(inputConfig_s, input_profile_switch) == 1 &&
               offsetof(inputConfig_s, input_profile_wii_sideways) == 1441,
               "portable mapping tables moved");
_Static_assert(offsetof(inputConfig_s, wii_profile_version) == 1621 &&
               offsetof(inputConfig_s, gamecube_ns2_version) == 1622,
               "portable mapping compatibility markers moved");
_Static_assert(24 + 688 + 9 + 2 + 256 == 979,
               "portable mapping record offset moved");
C
echo 'PASS portable profile record layout'
