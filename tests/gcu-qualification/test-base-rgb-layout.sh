#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
clang -std=c11 -fsyntax-only -I "$root/library/HOJA-LIB-RP2040/include" -x c - <<'EOF'
#include <stddef.h>
#include "settings_shared_types.h"
#include "devices/animations/rgb_modes.h"
_Static_assert(CFG_BLOCK_RGB_VERSION == 0x12, "RGB version changed");
_Static_assert(sizeof(rgbConfig_s) == 256, "RGB size changed");
_Static_assert(offsetof(rgbConfig_s, rgb_mode) == 1, "mode offset changed");
_Static_assert(offsetof(rgbConfig_s, rgb_speed) == 2, "speed offset changed");
_Static_assert(offsetof(rgbConfig_s, rgb_brightness) == 132, "brightness offset changed");
_Static_assert(offsetof(rgbConfig_s, rgb_idle_glow) == 134, "idle-glow offset changed");
_Static_assert(RGB_BRIGHTNESS_MAX == 4096, "brightness range changed");
_Static_assert(RGB_ANIM_AUTHENTIC == 0 && RGB_ANIM_NONE == 1 &&
               RGB_ANIM_RAINBOW == 2 && RGB_ANIM_REACT == 3 &&
               RGB_ANIM_FAIRY == 4 && RGB_ANIM_BREATHE == 5 &&
               RGB_ANIM_IDLE == 6, "animation identifiers changed");
EOF
printf 'Manufacturer RGB layout: pass\n'
