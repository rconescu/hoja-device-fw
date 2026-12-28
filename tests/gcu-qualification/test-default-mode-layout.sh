#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
clang -std=c11 -fsyntax-only -I "$root/library/HOJA-LIB-RP2040/include" \
    -I "$root/rp2040/gcu_1" -x c - <<'EOF'
#include <stddef.h>
#include "settings_shared_types.h"
#include "hoja_shared_types.h"
#include "utilities/autodetect.h"
_Static_assert(CFG_BLOCK_GAMEPAD_VERSION == 0x14, "gamepad version changed");
_Static_assert(sizeof(gamepadConfig_s) == 64, "gamepad size changed");
_Static_assert(offsetof(gamepadConfig_s, gamepad_default_mode) == 1, "wired offset changed");
_Static_assert(offsetof(gamepadConfig_s, gamepad_default_wireless) == 45, "wireless offset changed");
_Static_assert(offsetof(gamepadConfig_s, gamepad_defaults_split) == 46, "split marker changed");
_Static_assert(GAMEPAD_DEFAULT_MODE_AUTO == 0xFE && GAMEPAD_DEFAULTS_SPLIT == 1,
               "default marker changed");
_Static_assert(CORE_REPORTFORMAT_SWPRO == 0 && CORE_REPORTFORMAT_XINPUT == 1 &&
               CORE_REPORTFORMAT_SLIPPI == 2 && CORE_REPORTFORMAT_GAMECUBE == 3 &&
               CORE_REPORTFORMAT_N64 == 4 && CORE_REPORTFORMAT_SNES == 5 &&
               CORE_REPORTFORMAT_SINPUT == 6 && CORE_REPORTFORMAT_WII == 7,
               "default mode enum changed");
EOF
printf 'Manufacturer startup-mode layout: pass\n'
