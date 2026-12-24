# Upstream contribution plan — GC Ultimate V1

This is a proposal draft, not a submitted pull request. Preserve the installed `1798120004 / 0xB005` firmware and the private recovery and calibration data. Source audit and behavior matrix: [source-audit-upstream.md](source-audit-upstream.md).

## First reviewable change

The library battery series is isolated on [rconescu/HOJA-LIB-RP2040 `upstream-gcu1-battery`](https://github.com/rconescu/HOJA-LIB-RP2040/tree/upstream-gcu1-battery), based on upstream `faf3cad`. It contains measured Switch battery reports, wired GCU telemetry, helper guards and a self-contained host test. The series is four commits, ending at `fe5e12a`. Run its host test with `cmake -S tests/battery -B build/battery && cmake --build build/battery && ctest --test-dir build/battery --output-on-failure`. The broader GCU battery report tests in the device fork also passed 2/2 when pointed at this library worktree.

**Proposed pull-request title:** `battery: report measured GC Ultimate V1 state on Switch`

**Proposed summary:**

> The GCU-R4K currently reports a fixed Switch battery state. This change uses the existing PMIC and ESP32 HCI bridge telemetry to report a voltage-derived level and charging/external power in Switch report formats, including wired play. It leaves safety thresholds unchanged. The helper rejects missing and implausible samples and has a host test for bounds, monotonicity and display smoothing. Physical discharge-curve calibration and broad board regression remain open.

Do not submit this until the target firmware build and license/review expectations have been checked against the author's current branch. The library change depends on a compatible ESP32 HCI bridge for wireless telemetry; say so explicitly in the PR.

## Remaining review units

1. Configuration validation, profile persistence and input/IMU correctness. Split these by responsibility and include a regression test for each behavior change.
2. Bluetooth lifecycle and reconnect. Document the effects on Switch, Steam/SInput and Wii and qualify those modes on representative hardware before claiming compatibility.
3. Native Switch 2 USB enrollment, bounded own-identity wake and Classic gameplay handoff. A Classic/native host-address guard is now committed and host-tested as an uninstalled follow-up. Next move the production wake exchange out of `recovery/ram-standby/radio_probe.c`, remove bench logging from release builds, validate the guard across consoles and repeat physical wake tests. Present this as Switch 2 *wake plus compatibility gameplay*, not native Switch 2 Pro gameplay.
4. Board opt-in and installation/recovery documentation. Restore the upstream `.gitmodules` URL in that proposal branch and keep device-specific backups out of Git.

Switch 1 wake is a separate prospective feature. The wired host detector is not a persistent wireless selector, and Switch 1 uses a different BR/EDR wake procedure. Do not copy the external ESP32 demo into the HHL codebase without resolving its license and validating the radio behavior on the GCU's ESP32 revision.
