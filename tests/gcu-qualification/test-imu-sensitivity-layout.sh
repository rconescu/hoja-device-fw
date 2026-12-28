#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
clang -std=c11 -fsyntax-only -I "$root/library/HOJA-LIB-RP2040/include" -x c - <<'EOF'
#include <stddef.h>
#include "settings_shared_types.h"
_Static_assert(CFG_BLOCK_IMU_VERSION == 0x14, "IMU block version changed");
_Static_assert(sizeof(imuConfig_s) == 32, "IMU block size changed");
_Static_assert(offsetof(imuConfig_s, imu_gyro_sensitivity) == 14, "gyro settings moved");
_Static_assert(offsetof(imuConfig_s, imu_accel_sensitivity) == 17, "accelerometer settings moved");
_Static_assert(offsetof(imuConfig_s, imu_mode_disable_mask) == 20, "mode mask moved");
_Static_assert(IMU_SENSITIVITY_MIN == 50 && IMU_SENSITIVITY_MAX == 200,
               "IMU sensitivity range changed");
EOF
printf 'GCU IMU sensitivity layout: pass\n'
