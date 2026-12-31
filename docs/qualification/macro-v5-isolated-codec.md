# Opt-in all-mode macro source candidate

The frozen `1798534809` release rehearsal uses the qualified B5 V1–V4 record
and bounded macro engine. The installed `1798534805` does not expose B5.
The V5 assignment player is **not linked into a release image** and does not
add a configuration command or a Mac control. A source-only build with
`GCU_FACE_SEQUENCE=ON GCU_FACE_SEQUENCE_V5=ON` now loads a validated V5 record
once at startup and can play its mode-specific assignments. The frozen 4809
package and installed 4805 image have V5 assignment playback disabled.

`library/HOJA-LIB-RP2040/{include/input/face_sequence_v5.h,src/input/face_sequence_v5.c}`
defines an explicit
V5 wire format. The first eight bytes retain the FESQ magic, version and zero
reserved field; the next 144 bytes retain all four 36-byte legacy profiles.
The new suffix contains a count and at most eight assignments, each scoped to
one profile, one explicit operating mode and one mapped input trigger. Each
assignment contains at most eight timed steps with a 64-bit digital output
mask and one 12-bit analog output value. The largest payload is 1,020 bytes,
below the existing 4,076-byte record payload limit. The caller must supply
reviewed per-mode digital and analog output masks; the codec never assumes
that Wii, N64, GameCube and Switch share output meanings. System/recovery
outputs, opposing D-pad directions, duplicate assignments, invalid values,
malformed legacy data, oversize records and unknown versions fail closed.
The mode field distinguishes Switch, XInput, Slippi, GameCube, N64, SNES,
SInput and all three Wii layouts (Nunchuk, Classic, Sideways). Compile-time
assertions bind their IDs to the actual report-format enum so a future enum
change cannot silently reinterpret a saved assignment.

A validator review found that the first isolated draft used physical Switch
input indices to protect system controls in every mode. Wii HOME, XInput
Guide, N64 Start and GameCube Start occupy different report indices. The
codec now rejects mode-specific system controls as triggers and outputs,
checks each mode's code-space bounds and D-pad pairs, and observes all 64
mapped indices during playback. Sanitizer tests cover high-index Wii analog
output and cancellation. A conservative default policy now admits only
explicitly enumerated report outputs, with distinct Nunchuk, Classic and
Sideways Wii masks. The codec intersects any caller policy with this default,
so a caller cannot widen the set. The production Classic serializer treats
L/R as analog travel and derives its click, which the policy preserves.
The mapper calls the V5 bank after remapping, turbo and legacy sequences, and
before output-reactive RGB. Unlike the legacy common-slot path, it maps each
report format and Wii extension layout to an explicit V5 mode. The legacy
engine remains disabled for Wii and N64, while the V5 bank may run there.
V5 records with a legacy macro and a V5 assignment in the same profile and
common-slot mode are rejected; otherwise the two engines could transform
each other's output. Existing legacy macros retain their behavior.

The sanitizer test decodes legacy V1–V4, round-trips the new format, fills all
eight assignment slots, injects invalid fields and lengths, verifies that
rejected encode/decode calls leave their destinations unchanged, and fuzzes
10,000 single-bit mutations. It also rejects system controls and opposing
D-pad directions under all ten mode IDs. The existing production V4 test separately
proves that an unknown future record blocks a save without a flash write and
that restoring the exact V4 record re-enables the old assignment. These are
host-memory tests, not controller flash or radio tests.

An isolated mapped-input player exercises one validated assignment. It starts
only after a neutral trigger sample, suppresses the trigger while playing,
cancels on another input or disconnect, does not retrigger while held, and
requires a new release after a profile/mode change or clock regression. The
test covers digital then analog output, completion, cancellation and
disconnect. It does not yet prove integration with the production report
schedulers or report-format serializers.

An isolated two-core bank now selects among eight assignments. It requires a
neutral report before arming, rejects simultaneous assignment triggers, keeps
the two report cores' playback state separate, and cancels on disconnect or a
profile/mode change. Sanitizer tests exercise competing triggers, switching
assignments, disconnect/rearm and core separation. Production publication of
the bank still needs an atomic generation handoff and target stack/RAM budget;
these tests do not claim those integrations exist.

The record-pool harness now also links the actual RP2040 record allocator
with emulated flash. It writes a V4 FESQ record, decodes it without altering
flash, tears a proposed V5 sector write after its first 32 payload bytes,
reboots and still reads V4 without a new assignment, commits V5, reboots,
decodes it and plays its mapped output through the isolated bank, then restores
the **exact** V4 bytes and checks an unrelated saved record. The host test
passes under ASan/UBSan. This models record allocation and flash readback,
not full private-area restoration or ROM access after a nonbooting image.

The codec and player now compile as part of the opt-in production face-sequence
source set. The host tests and record-pool fault test compile those same library
files. This removes the test-only source fork. On source builds after the frozen
4809 package, the V4 runtime validates a V5 record at startup, publishes its
legacy profiles for read and playback, and rejects V4 saves to preserve the V5
suffix. Malformed V5 records and unknown versions fail closed. The separate
opt-in V5 runtime loads its bank once; a settings-triggered mapper reinit does
not mutate the live bank across report cores. A future V5 write must request
a reboot before its assignments can become active. Disconnect, host handoff,
profile or mode changes, unsupported modes, time reversal and competing
triggers cancel playback and require neutral rearming. No V5 configuration
command, Mac editor or release capability is advertised.
The bank setup no longer allocates a whole bank on the caller's stack. It
validates the complete record before updating the destination in place; an
invalid record leaves the prior bank unchanged. Live bank publication remains
out of scope; the startup-only implementation avoids that race.
Seven face-sequence sanitizer targets and the emulated production record-pool
fault test passed. A full 4809-option RP2040 build with V5 enabled passed the
closed-case symbol and resource checks at 502,788 / 978,944 B FLASH and
141,492 / 262,144 B linked RAM. Its BIN SHA-256 is
`56644738e7c03f8fa412fa75f704d877bcdbf45e8e1b9e274ff768c5ae833bb4`.
This source experiment was not packaged or installed. Relative to the earlier
full-option source build without V5 playback (497,924 B FLASH and 137,684 B
linked RAM), it adds 4,864 B FLASH and 3,808 B linked RAM. The comparison is
source-build characterization, not a physical latency or battery measurement.

The Cortex-M0+ `-O3 -fstack-usage` gate measured 336 B for `validate_wire`,
184 B each for `macro_v5_decode` and `macro_v5_read_legacy`, 176 B for
`macro_v5_player_configure`, and 24 B for `macro_v5_bank_configure`. The
validated decode path's sum of frames is 584 B, below its 768 B budget.
Before this change the decoder and player configuration frames were 1,280 B
and 1,264 B respectively. These static frames do not establish physical
per-core high-water or Bluetooth scheduling latency. The startup initializer's
own measured frame is 184 B; the V5 startup path is bounded at 768 B and the
report path at 176 B by sums of compiler frames. These are source bounds,
not dynamic high-water results.

Before release integration: validate per-mode output against every actual
serializer and physical console; add a version-gated, recoverable V5 write
protocol and Mac editor; prove reboot-after-save and interrupted migration;
then qualify full private-area recovery on the physical board. Existing V4
data must never be rewritten merely on read. Until those gates pass, keep V5
playback disabled in release builds and the frozen release bytes unchanged.
No physical controller write was performed for this work.
