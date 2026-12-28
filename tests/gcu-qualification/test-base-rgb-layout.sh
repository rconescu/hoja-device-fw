#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
clang -std=c11 -fsyntax-only -I "$root/library/HOJA-LIB-RP2040/include" -x c - <<'EOF'
#include <stddef.h>
#include "settings_shared_types.h"
_Static_assert(CFG_BLOCK_RGB_VERSION == 0x12, "RGB version changed");
_Static_assert(sizeof(rgbConfig_s) == 256, "RGB size changed");
_Static_assert(offsetof(rgbConfig_s, rgb_brightness) == 132, "brightness offset changed");
_Static_assert(offsetof(rgbConfig_s, rgb_idle_glow) == 134, "idle-glow offset changed");
_Static_assert(RGB_BRIGHTNESS_MAX == 4096, "brightness range changed");
EOF
printf 'Manufacturer RGB layout: pass\n'
