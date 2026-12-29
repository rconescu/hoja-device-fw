#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/catalog.c" <<'EOF'
#include "input_shared_types.h"
_Static_assert(SWITCH_CODE_FLICK_UP == 26 && SWITCH_CODE_FLICK_RIGHT == 29,
               "Switch flick output codes changed");
_Static_assert(SWITCH_CODE_LX_RIGHT == 18 && SWITCH_CODE_RY_DOWN == 25 &&
               XINPUT_CODE_LT_ANALOG == 15 && XINPUT_CODE_RY_DOWN == 24,
               "Switch or XInput analog output codes changed");
_Static_assert(N64_CODE_LX_RIGHT == 14 && N64_CODE_LY_DOWN == 17 &&
               GAMECUBE_CODE_L_ANALOG == 12 && GAMECUBE_CODE_RY_DOWN == 21 &&
               SINPUT_CODE_LT_ANALOG == 11 && SINPUT_CODE_RY_DOWN == 35,
               "legacy or Steam analog output codes changed");
_Static_assert(WII_CODE_CC_HOME == 31 && WII_CODE_POINTER_RECENTER == 44 &&
               WII_CODE_EXTENSION_TOGGLE == 45, "Wii status output codes changed");
_Static_assert(WII_CODE_NUNCHUK_X_RIGHT == 13 && WII_CODE_CC_L == 25 &&
               WII_CODE_CC_LX_RIGHT == 32 && WII_CODE_POINTER_DOWN == 43,
               "Wii analog output codes changed");
_Static_assert(WII_CODE_REMOTE_FLICK_UP == 46 &&
               WII_CODE_NUNCHUK_FLICK_RIGHT == 53, "Wii flick output codes changed");
int main(void) { return 0; }
EOF
clang -std=c11 -Wall -Wextra -Werror \
  -I library/HOJA-LIB-RP2040/include "$work/catalog.c" -o "$work/catalog"
"$work/catalog"
echo 'PASS pinned manufacturer remap output enum values'
