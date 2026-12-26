# GCU-06 RGB, profiles and optional input automation

**Status: Completed as an offline source increment; not physically accepted or
approved for installation.** The protected installed RP2040 `1798120004` and
ESP32 `0xB005` were only read. GCU-05's optional powered-standby physical gate
remains open; the owner explicitly requested that GCU-06 proceed nonetheless.

## Reused functionality and correction

The existing opt-in RGB ID 8 rule engine, manufacturer-overlay priority,
profile handoff, face-only turbo ID 9, face sequences ID 10, native editors and
private backup formats were retained. Profile zero remains automation-free;
Wii and N64 layouts suppress face automation. The standard manufacturer mapper
and status indications are preserved when options are disabled.

A version-2 turbo record previously disabled automation on load but was still
readable as zero settings and could be overwritten by an older firmware's
config save. A new regression test fails against the previous source at that
read. The runtime now marks any present unsupported, malformed or invalid ID 9
record unavailable. Gameplay uses ordinary physical input, while config reads
and saves fail closed without replacing its bytes. A missing record still
permits the current schema to be created. The implementation is in library
commit `f4ca93187049f2d979c894facd89039710e29a45`.

## Qualification

| Check | Result and scope |
| --- | --- |
| Turbo regression | Previous source failed the new future-schema test; corrected source passed 3/3 C tests, including host-handoff failure and no-flash-write assertion. |
| Sanitizer and concurrent runtime | Turbo 3/3, face sequence 3/3 and RGB 1/1 passed under ASan/UBSan; the same seven tests passed under ThreadSanitizer. These run production engines with host HAL shims. |
| Supported report formats | Eight production encoder tests passed under ASan/UBSan: Switch, GameCube, Slippi, SNES, XInput, SInput, Wii and N64. Wii/N64 face automation remains suppressed. |
| Persistent virtual configuration | Turbo 1, face sequence 1 and RGB 2 Python suites passed with virtual flash. They model restart, settings and failure paths, not actual flash endurance. |
| Private optional-record helpers | Turbo 3/3, RGB 4/4 and face-sequence 3/3 backup/restore tests passed. These are simulated USB and archive checks, not a physical ROM restoration. |
| Official HHL application | Pinned HHL Gamepad Config `811c6e0` passed 21 browser operations against a virtual controller linking production WebUSB, settings and record handlers with RGB, turbo, sequences and profile handoff enabled. The attached controller did not run this opt-in image. |
| Native apps | Swift core tests passed 55 with one optional owner-package test skipped; release macOS app and unsigned iPhone app bundles built. Their live optional-feature editing remains unverified. |
| Integrated target and reproducibility | Two fresh all-option RP2040 builds with pinned FLOSS durability patch and `SOURCE_DATE_EPOCH=1798250802` matched: UF2 SHA-256 `135920215054dc9c507cc4fabb25eae14f833fe783d0d16212c26afd5783d290`, BIN SHA-256 `78daabd5d6e060f422152edacf582a44e7195c210008b8856ac9e49e549cc8d4`. Application BIN 458,948 B, linked FLASH 458,948 / 978,944 B, RAM 133,820 / 262,144 B. Both builds are ignored qualification artifacts, not deployment packages. |

## Physical and recovery gates

The installed image has none of these opt-in ID 8–10 records. Before any
RGB/automation deployment, qualify live optional-record backup and restoration
through the independent ROM recovery path, then separately authorize a
reviewed image. On hardware, check manufacturer status LEDs before and after
RGB rule changes, color and current draw, low-battery and charging transitions,
safe profile and forbidden modes, button timing, turbo/sequence cancellation,
mode switching, configuration persistence, and HHL recognition. The protected
Switch 2 sleep, power-on wake and gameplay flow must pass again after any new
installation. Neither this source build nor the apps prove those behaviors.

GCU-07 remains unstarted. The broader Goal is incomplete.
