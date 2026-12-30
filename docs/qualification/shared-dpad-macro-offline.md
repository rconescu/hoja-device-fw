# Shared D-pad macro playback (offline source qualification)

`GFM2` extends the optional B5 V3/V4 macro engine to play face/D-pad-only
sequences in GameCube, Slippi, SNES, XInput and Steam Input modes. The
production format policy asserts that mapped face slots 0–3 and D-pad slots
4–7 have the same meaning as in Switch mode. A V4 D-pad trigger is admitted;
V3 remains face-triggered. Wii and N64 are excluded. Shoulder and digital
trigger outputs or triggers remain Switch-only because their slot meanings
differ by mode. System controls and analog travel are never synthesized.

The B5 record and four-profile storage schema are unchanged. Firmware with
`GFM1` retains face-only cross-mode behavior, and older firmware does not
advertise either marker. The Mac reads the marker and describes the supported
behavior without changing the guarded editor or saved record format. Its
trigger guidance calls L/R Switch-only and the USB page render suite passes
with the corrected text.

The production engine and concurrent runtime passed three ASan/UBSan C
tests. The report-format policy test covers all supported and excluded modes,
D-pad output, cancellation (including the GameCube R slot) and shoulder
rejection. The focused Mac marker and rendering tests and complete Swift
suite passed: 61 Mac tests with five owner-only skips, 272 core tests with
one owner-only skip and 10 Apple tests. The signed Mac release build passed.
The pinned HHL app completed 28 browser-to-production-handler virtual checks,
including calibration, backup restore and 64 saves across record wrap.

Two separate integrated full-option RP2040 builds matched exactly: BIN
SHA-256 `831f4f1db03918143a52beaeb7cb03fd11a893ba4e01f6e898a4a36de86a9c93`,
UF2 SHA-256 `bd640de86a365bd7fc512b01125f40689513c7edba74f98389450621fbf3872d`.
The recovery-symbol and static budget gates passed at 496,628 / 978,944 B
application flash and 139,752 / 262,144 B linked primary RAM. Runtime
headroom and radio delivery are not measured by this build.

The owner-local
`GCU-R4K-Local/Leviathan-Integrated-Source-Rehearsal-1798534807-gfm2-final`
package binds this source pair, the pinned ESP32 `0xB005` image and the updated
Mac app. Its six SHA-256 entries and app ZIP integrity pass. It is explicitly
marked **offline source rehearsal, not authorized for installation**; the
standalone recovery kit is separate. Physical gameplay, cancellation and LED
response remain unverified. No installed firmware or controller setting
changed for this increment.

## V3 shared-layout cancellation correction

The cross-mode audit found that V3 face-triggered playback did not sample
D-pad inputs as triggers, and the shared-layout cancellation scan began at
slot 8. Pressing a physical D-pad direction could therefore leave that macro
active. Library `15b3d8b` starts the V3 cancellation scan at slot 4 while
retaining slot 8 for V4, whose trigger sample already includes D-pad. A new
production-code regression fails against the preceding library revision and
passes after the correction. Three ASan/UBSan face-sequence tests, the
production report-mode policy, eight serializer tests and the virtual B5
persistence/fault test pass. Two independent
full-option builds match: BIN SHA-256
`60f604de2db2664ba0fcd7c076d6fce82a9eb13eb6b88a2c3914a34e46b5851f`,
UF2 SHA-256
`bda477e6a541d9a889c96caa3cfd7316dd675b992cc7153281e111f937050e3f`.
Application FLASH is 496,644 / 978,944 B and linked primary RAM is
139,752 / 262,144 B. This is a 16-byte FLASH increase from the prior GFM2
build, with no linked-RAM change.

The newer owner-local
`GCU-R4K-Local/Leviathan-Integrated-Source-Rehearsal-1798534807-gfm2-cancel`
package contains this corrected image, ESP32 `0xB005` and the latest Mac app.
Its six package hashes and ZIP integrity pass. It supersedes the earlier
`gfm2-final` rehearsal for offline review and remains **not authorized for
installation**. Physical macro cancellation in every supported mode remains
unverified.

The current B5 store contains one 36-byte sequence per saved profile. A
single Switch-indexed mask cannot express arbitrary N64/Wii outputs or
several mode-specific macros without a versioned storage change. That is a
firmware/schema limitation, not a proven radio or controller hardware limit.
Such a change would need a new private flash record, Mac and recovery-kit
migration, and manufacturer coexistence tests. Do not deploy that storage
migration before private-record restoration on the physical board is
qualified; the current bounded macro engine remains the release baseline.

The existing production-runtime test now also preserves an exact V4 private
record, injects an unknown future version, verifies that read and save both
fail without a flash write, then restores the exact V4 bytes and verifies the
old assignment loads again. All three face-sequence C tests pass with
AddressSanitizer and UndefinedBehaviorSanitizer. This proves a fail-closed
source boundary and exact-record rollback under simulation. It does **not**
implement V5, prove a full private-area restoration on the controller, or
qualify an arbitrary all-mode macro schema. The 4808 firmware bytes and
installed 4805 pair remain unchanged.

An [isolated V5 codec candidate](macro-v5-isolated-codec.md) now covers the
versioned wire layout, mode-scoped assignments, analog value validation and
legacy V1–V4 decode under ASan/UBSan. It is deliberately outside the target
firmware build; runtime playback, configuration transport and private-sector
migration remain unimplemented.
