#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
clang -std=gnu11 -I library/HOJA-LIB-RP2040/include -x c -fsyntax-only - <<'C'
#include <stddef.h>
#include "settings_shared_types.h"
_Static_assert(CFG_BLOCK_GAMEPAD_VERSION == 0x14, "gamepad version changed");
_Static_assert(offsetof(gamepadConfig_s, gamepad_color_body) == 8, "body moved");
_Static_assert(offsetof(gamepadConfig_s, gamepad_color_buttons) == 12, "buttons moved");
_Static_assert(offsetof(gamepadConfig_s, gamepad_color_grip_left) == 16, "left grip moved");
_Static_assert(offsetof(gamepadConfig_s, gamepad_color_grip_right) == 20, "right grip moved");
C
echo 'PASS Switch display color layout'
