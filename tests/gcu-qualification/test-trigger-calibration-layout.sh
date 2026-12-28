#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
clang -std=c11 -fsyntax-only -I "$root/library/HOJA-LIB-RP2040/include" -x c - <<'EOF'
#include <stddef.h>
#include "settings_shared_types.h"
_Static_assert(CFG_BLOCK_HOVER == 1 && CFG_BLOCK_HOVER_VERSION == 0x15,
               "hover command or layout changed");
_Static_assert(sizeof(hoverConfig_s) == 256 && sizeof(hoverSlot_s) == 4,
               "hover layout changed");
_Static_assert(offsetof(hoverConfig_s, config) == 2,
               "hover slots moved");
_Static_assert(offsetof(hoverConfig_s, trigger_hw_version) == 146,
               "trigger hardware version moved");
_Static_assert(offsetof(hoverConfig_s, trigger_hw[0]) == 147 &&
               offsetof(hoverConfig_s, trigger_hw[1]) == 148,
               "trigger hardware choices moved");
_Static_assert(TRIGGER_HW_VERSION == 1 && TRIGGER_HW_CHOICE_MASK == 3 &&
               TRIGGER_HW_DETECTED_MECHANICAL == 0x80,
               "trigger hardware semantics changed");
EOF
printf 'GCU trigger calibration layout: pass\n'
