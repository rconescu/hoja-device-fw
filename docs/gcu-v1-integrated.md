# GC Ultimate V1 integrated release candidate

This page describes the preserved `1798035900` baseline. A newer, separately packaged [native HOME wake integration candidate](qualification/native-wake-rc.md) remains uninstalled and awaits controlled physical evaluation.

**RP2040 build 1798035900 and stock ESP32 HCI bridge 0xB005** are the consolidated candidate for controlled physical evaluation. Start with the [final audit](qualification/final-audit.md) and [ordered acceptance plan](qualification/final-physical.md). Physical validation is pending.

The release preserves the previous measured battery, external power and charging implementation and adds firmware-backed configuration persistence, calibration failure handling and small input-loop optimizations. It retains Switch compatibility radio mode and native wired GameCube mode. Native wireless enrollment, HOME wake and reconnection remain unresolved. The [feature inventory](qualification/switch2.md) documents the protocol and physical boundaries.

## Package contents

- Application UF2 and BIN in **rp2040**, with a build manifest and SHA-256 integrity list.
- Pinned official B005 bridge and original rollback images for both processors.
- **Recover.command** with Apple Silicon runtime, standalone recovery tooling, no-flash preflight and an explicit guided candidate installation.
- **source-revisions.json**, **offline-test-results.txt** and the **qualification** reports.

Use [the owner recovery guide](qualification/recovery-owner.md) for the owner recovery workflow. The original private stick, trigger and IMU backup is adjacent to the extracted kit on the owner's Mac. The backup stays separate from the archives and public source.

## Installation

Open **Recover.command** in the integrated package. Menu **9** guides a preflight without writing flash, and menu **10** guides installation with explicit confirmation for each processor. The preflight runs again as the first part of the guided install so both routes are checked in the same session. Both can be called from Terminal as **--preflight** and **--install-candidate**. Leave the controller in normal USB mode at the start.

After verifying both original ROM routes, the launcher writes the pinned bridge through the ESP32 ROM and checks all three digests. It then copies the candidate UF2 through RP2040 BOOTSEL, with explicit confirmation, and verifies both running versions after reconnecting. Open HHL Gamepad Config for your settings and calibration. The integrated kit also has **Diagnose.command** and an isolated, SRAM-only HOME/standby diagnostic. The [physical plan](qualification/final-physical.md) covers the order, timing evidence and rollback.

The earlier baseline is documented in the [1798031577 report](qualification/continuation.md). Its predecessor and initial gate evidence are in the [1798029733 report](qualification/README.md).
