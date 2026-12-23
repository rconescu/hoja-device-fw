# GC Ultimate V1 pre-deployment qualification

**Disposition: hold deployment.** Candidate build **1798029733** is reproducible and packaged with the stock B005 bridge. Gate 1 fails the native wireless objectives. Gates 2, 3 and 4 are conditional. This report does not authorize physical testing or experimental flash.

| Gate | Status | Evidence and remaining work |
| --- | --- | --- |
| **1. Maximum Switch 2 functionality** | **Fail** | Retains the native wired GameCube implementation and Switch compatibility transport. Updated battery, external power and charging telemetry passed host report/link tests. Compatibility host behavior and stored bonds passed synthetic-peer tests. The required native enrollment, persistence, reliable display wake and gameplay reconnect are unestablished. The public wake-only observation separates display wake from the later 5 ms connection but still leaves legitimate enrollment and console behavior open. Physical verification is required for battery UI, low-battery notices, inputs, haptics, motion and compatibility reconnection. |
| **2. Manufacturer tool** | **Conditional** | Actual official app modules ran in Chrome with the emulated USB controller and exercised settings, backups, profiles, updater decisions, a PICOBOOT install/readback, corrupt readback handling a Start fresh reset and a wireless update that wrote all three stock bridge regions to ESP32 emulated flash. Generated ABI sections match. Sanitizer-backed tests caught and covered the firmware configuration access defects described in the regression report. Physical USB, calibration, persistence and both manufacturer flash workflows still require testing. |
| **3. Hardware-emulated QA** | **Conditional** | Exact ESP32 applications and original ESP32 ROM recovery executed. Exact SRAM recovery helper executed. Actual RP2040 stock/candidate binaries were attempted in two emulator families without reaching USB enumeration. Tests cover the settings parser, HLINK, host bonds and report serialization. Real board peripherals, mixed-processor co-simulation, full USB and console/RF behavior remain unqualified. |
| **4. Independent recovery** | **Conditional** | Dedicated owner kit bundles portable macOS ARM64 tooling, known original and compatible firmware, hash validation, menu launcher, private calibration support and direct CH340 USB access for Macs without a serial driver. SHA-256 and dependency loading passed from a relocated, network-denied copy. The ESP32 ROM restoration and separate RP2040 RAM helper executed in emulation. The combined SW15/SW14 to SW16/CH340 path is supported by ROM and board design and requires read-only physical verification. |

## Files

- [Switch 2 capability matrix](switch2.md)
- [Manufacturer configuration matrix](manufacturer.md)
- [Regression and failure-injection report](regression.md)
- [Emulation fidelity and coverage](emulation.md)
- [Offline results](offline-test-results.txt)
- [Owner recovery guide and decision tree](recovery-owner.md)
- [Physical acceptance plan](physical-plan.md)
- [Build and harness reproduction](reproduce.md)

## Release boundaries

Build **1798029733** includes the previous integrated battery behavior and the new configuration parser bounds checks. It requires the stock **0xB005** bridge for the new HCI runtime path. Original **1752900969** and **0xA02C** are the matched rollback pair. The visible local owner package contains both and the SRAM helper. The private calibration is held in its adjacent owner-only directory and is excluded from both archives and source commits.

The RP2040 BOOTSEL procedure is independent of either application. The ESP32 ROM is also independent of both applications when its reset/strap and serial routes are accessible. The SRAM helper uses RP2040 BOOTSEL and the onboard USB mux/CH340 to reach the ESP32 ROM. The stock ZR + Start fallback uses a working original RP2040 application. Direct SWD and 3.3 V UART are documented service paths pending test-point access on this unit. Validate both primary paths with the owner's guide before experimental flash.
