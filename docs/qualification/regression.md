# Regression and failure injection

## Baselines and resource evidence

| Combination | Role and evidence |
| --- | --- |
| Original RP2040 **1752900969** and ESP32 **0xA02C** | Historical read-only device identification matched archived vendor releases. The original ESP32 runs to app startup in emulation. The original RP2040 was loaded in both emulators and did not enumerate. |
| Upstream RP2040 GCU 1 **1794646069** and ESP32 HCI **0xB005** | Vendor known-good reference combination by release and driver selection. Stock ESP32 B005 and audited source build booted in the emulator. Stock RP2040 recovery and app vectors attempted. No paired-console baseline run in this turn. |
| RP2040 candidate **1798029733** and stock ESP32 HCI **0xB005** | Full target build and clean checkout rebuild matched for UF2, BIN and generated manifest. Flash app used 428,028 of 978,944 bytes. RAM used 130,988 of 262,144 bytes. The HOJA bootloader build used 29,396 of 32,512 bytes flash and 56,184 bytes RAM. Application/headroom use comes from linker memory reporting. |

The previous bench evidence and release artifacts remain preserved. This turn independently re-ran the sanitizer-backed battery and HLINK suites, FLOSS host suites and recovery mocks. GCU 2S and ProGCC 3+ builds exercised the shared library changes outside the R4K target. The tested 4 ms GameCube report and 20 ms wired ADC intervals are source/configured values. No physical end-to-end timing distribution was sampled.

| Regression area | Evidence and disposition |
| --- | --- |
| Wired native GameCube and Switch battery, charge and power | Real host-compiled serializers, thresholds, fallback and ADC bridge exchange. Physical UI, time to update and low-battery notifications pending. |
| Compatibility connection, bond persistence, sleep and reconnection | FLOSS synthetic peers and persisted keys test host behavior. Console awake reconnect, Switch 2 sleep and real controller duty cycle pending. |
| USB enumeration, Switch, Steam/SInput, XInput and Slippi | Existing target build compiles modes. Chrome recognized an emulated Switch configuration interface. Physical USB negotiation and mode switching pending. |
| GameCube, N64, SNES and Wii | Existing board gates and protocol cores retained. Joybus/PIO signaling, console and Wii wireless timing require physical consoles or validated peers and peripheral models. |
| All buttons, sticks, triggers, calibration, IMUs, rumble and RGB | Official config application exercised operation-level packet/storage behavior. Full input scan, physical extremes, drift, IMU response, charging/rumble interaction and LED output pending. |
| Settings memory safety | Confirmed existing size-validation gaps and an incompatible callback type. Added length, destination, focus-index and reply bounds protections and corrected the callback type. Real C tests checked valid read/write, chunk-size and index errors, wrong terminal size, a short packet, omitted input and oversized reply under ASan/UBSan. |
| Timing and consumption | Linker memory results, SRAM helper digital waits, previous host performance tests. Real radio duty cycle, current, event timing, latency percentiles and polling stability pending. |
| Boot, unexpected resets and interface failures | Dual-emulator RP2040 observations, independent ESP32 boots and ROM flash recovery, timed-out browser ACK. Neither emulator reaches the complete R4K application path with its real peripherals. |

## Failure injection

| Fault | Evidence | Result |
| --- | --- | --- |
| Absent or truncated configuration packet, invalid focus, chunk index, or declared length | Compiled product firmware functions with ASan/UBSan and deterministic assertions. | Pass for tested inputs. Valid chunks and completion still work. |
| Corrupt private backup, failed calibration readback, wrong controller version | Existing calibration restore mock tests plus private SHA-256 and shape validation in the kit. | Corrupt package or values fail before persistence. |
| Radio migration interrupted after erase and partial app write | Espressif emulator, flash fixture with missing bridge application regions. Repeated with the driverless CH340 recovery code and mocked USB endpoints. ESP32 ROM detected, all three old regions rewritten and compared with original files, then old application started. | Pass in model. Physical strap, CH340 and power-loss conditions pending. |
| RP2040 flash blank / interrupted | Dual-core emulator with blank flash reached ROM code but did not enumerate. ROM-volume workflow evidence is vendor documentation and compiled helper SRAM entry testing. | Conditional. Verify ROM and correct UF2 copy on the actual board. |
| Incompatible RP2040 and ESP32 versions | HLINK rejects legacy replies, protocol mismatches, short frames and invalid bridge versions. Browser migration checks the RP2040 capability. The official wireless updater migrated the ESP32 emulator to B005, and the final three region contents matched the vendor files. The two complete processor images were not run together on a shared emulated bus. | Tested at protocol level. |
| Lost save acknowledgement or disconnect | Browser fixture missing ACK, USB disconnect/reopen and corrupt PICOBOOT firmware readback. Recovery mock prevents Save All on calibration readback mismatch. | No successful status reported for missing response. Physical flash transaction/power loss pending. |
| Failed wireless handshake and wrong peer | FLOSS synthetic peer, link timeouts and compatibility reconnect test coverage. | Host behavior covered. Console native BLE, RF retry and interference unqualified. |
| Both applications unavailable | Independently exercised flash erase/corruption and radio ROM restore, SRAM helper on RP2040 with sentinel flash, and the stock recovery/verification tooling in separate models. | Conditional until the actual RP2040 ROM-to-CH340 chain is verified. |

Binary and result evidence accompany the integrated package in **offline-test-results.txt**, **SHA256SUMS** and **source-revisions.json**.
