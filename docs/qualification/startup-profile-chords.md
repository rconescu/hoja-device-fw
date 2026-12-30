# Optional startup profile shortcuts

### Capture + Power source continuation (2026-12-30)

The same three reserved global-record bytes now admit a versioned `C8`
marker. Bit 4 enables a **Capture-only startup shortcut** and bits 5–6 choose
one of four saved profiles. This means hold Capture while pressing the
external Power button; firmware reads Capture after the PMIC has latched
power. The original `C7` Capture + D-pad shortcuts remain readable. A plain
Power start still restores the last durable profile. Recovery, pairing and
mode chords retain their existing priority. BA/2 is the opt-in read/edit
protocol; BA/1 remains available for older source clients and hides the new
selector. A BA/1 write cannot silently erase an enabled BA/2 selector.
The updated Mac app probes BA/2 and falls back to BA/1, displays the single
selector only when BA/2 is present, and binds its shortcut backup to the
protocol version. The testable source format and GUI are **not installed**.
Physical Power-hold timing, button sampling, restart persistence and reserved
chord priority still need controlled acceptance.

The focused C chord suite, the production profile/WebUSB virtual controller
under ASan/UBSan, three Swift codec/backup/edit tests, the production secure
GATT callback suite and the Leviathan Mac release bundle passed. The full
Swift suite passed 60 Mac tests (five skipped), 267 core tests (one skipped),
and 10 Apple UI tests with no failures. The signed bundle and all 94
canonical brand assets passed validation. The
full-option GCU-R4K target linked at 496,796 B application FLASH and
139,752 B primary RAM; its BIN SHA-256 is
`fb251b52a434151329b1662ea6d10905fdb0efb8ba269e5ea97395c56b14768f`
and UF2 SHA-256 is
`b41fcd5c7ad322503e692dca7647c44ca7e1a0023bb15c49a9e210bb73cbf0e7`.
This is a source build `1798534807`, not an installation artifact. The
production virtual test confirmed a BA/2 save, Capture-only selection,
restart, and rejection of a legacy BA/1 write that would erase it. Physical
Power-latch duration, Mac BLE communication and live HHL coexistence remain open.
The feature source is committed on the personal library fork at `e4c21ef`;
the parent repository pins that dependency.

The pinned official HHL application also completed 27 browser-to-production-
handler virtual operations plus a retention check with BA/2 enabled. Its
calibration, backup/restore, profile switch and 64 sustained settings saves
preserved the two startup-selector bytes along with the optional host, RGB,
turbo, face and idle records. The first retention check incorrectly compared
the active-profile byte, which HHL is allowed to change; the corrected check
validates the BA/2 reply and compares only the two persisted selector bytes.
This is manufacturer-app simulation, not physical USB qualification.

The native Mac **normal USB** page now has the same optional BA/2 read with
BA/1 fallback, five visual slot selectors, and private `.gcsc` export/import.
Import is verified against the current controller, firmware and wire version,
then loaded for review without sending a write. Its
edit path requires a previously exported matching nine-block `.hjb2` backup,
the matching shortcut export, unchanged firmware and two fresh shortcut reads.
It uses a separate seven-byte USB mutation gate, sends one compare-and-set
request, requires the durable ACK, verifies two immediate readbacks and then
rechecks settings and shortcuts. Missing ACK is treated as uncertain and is
not retried. Source tests cover version fallback, a torn read, stale backup,
lost ACK and successful persistence. This path remains **uninstalled and
physically unqualified**; installed 4805 exposes no BA command, so its editor
is unavailable. No live controller setting was changed during this work.
The Mac test suite passed 61 Mac tests (five skipped), 270 core tests (one
skipped), and 10 Apple UI tests; the affected bridge, startup state-machine,
stateful USB and offscreen page-render checks passed after the final import
control. The skipped tests require owner-local artifacts or live hardware and
are not evidence of physical shortcut acceptance.

This is an offline source increment. The installed RP2040 diagnostic and ESP32
`0xB005` are untouched. No owner-facing firmware package includes this option.

`GCU_STARTUP_PROFILES=ON` adds Capture + exactly one of Up, Right, Down or Left
at startup. Each direction can be disabled or assigned to one of the four
existing saved profiles. L + Plus and R + Plus are checked first for recovery;
Plus pairing, Minus, HOME, the other face buttons and multiple D-pad directions
block shortcut selection. A + Power may still start the controller in Switch
mode. When a shortcut selects a profile, its D-pad direction is removed from
mode selection, while the profile is loaded before mapper and radio setup.
An enabled, valid startup chord selects the profile immediately and queues the
existing global record writer to make it the next power-on default. It writes
one record only when the selected profile differs from the durable choice.
An interrupted write leaves the prior whole record as the next boot's default;
the current boot may continue using the selected profile. Automatic host
profile handoffs remain temporary and do not change the durable choice.
If the stored selected profile is missing or fails its record checksum, the
next boot falls back to slot zero and repairs the global selection through the
ordinary task writer.
The shortcut edit command refuses to run while any global/profile save is
pending or a temporary host-selected profile is active. This avoids saving
mixed global/profile settings under the wrong active index.

The extension stores three bytes in the existing global settings-record header:
magic `C7`, a four-bit enable mask and four packed two-bit profile indices.
Without the marker the feature is disabled. Stock firmware ignores these
header bytes and may clear them on its next settings save; that is a safe
downgrade but loses shortcut preferences. The manufacturer block layout,
calibration, host records, pairing data and profile record layout are unchanged.

Authenticated BLE or the existing USB configuration channel uses `BA 01 00`
to read and `BA 01 01 <old enabled> <old targets> <new enabled> <new targets>`
to compare and write. A write is rejected if the old values no longer match.
The settings task performs the record write and replies only after success;
three failed attempts yield an error. The native Mac editor requires freshly
exported, device-bound active-settings and shortcut backups, an exact response
and two identical reads. The `.gcsc` shortcut file carries no pairing keys or
calibration, but is bound by firmware pair, controller MAC and SHA-256. Import
checks all three before presenting restore choices, and the app requires a
fresh current backup before writing them back.
A timeout is an unknown result, so the app clears its cached configuration.

Offline qualification: the production WebUSB/profile handlers in the virtual
controller passed successful write, restart, stale-source rejection, read-during-
write refusal, failed-flash rollback and disabled-chord cases under ASan/UBSan.
The revised persistent-selection cases verify the next process reloads the
selected profile, repeating the same chord adds zero writes, and a torn global
record retains the previous selection after restart. Corrupting the selected
profile record falls back to slot zero on restart.
The same production virtual handler retained the shortcut bytes through a
manufacturer PROFILE SWITCH and SAVE_ALL transaction.
The secure BLE GATT allowlist passed its callback test under ASan/UBSan. The
pure chord decoder passed its focused sanitizer test. Swift codec/state-machine
tests and the native Mac build passed. The opt-in RP2040 target build linked
within flash/RAM limits. This evidence does not establish physical button
sampling, actual BLE edit, HHL app coexistence or power-cycle persistence.
The pinned opt-in RP2040 UF2 SHA-256 is
`c98fad62015c7ea4e96a9dfa34764fd4257fefd8883592fc6c3fd0e5aea3d0bb`
(439,844 B flash / 956 KiB, 131,336 B RAM / 256 KiB). With this feature flag
off and the same pinned timestamp, the prior turbo-only image remains
byte-identical: SHA-256
`0f5176b32bcad913c7318b01d097000d901e6a073a395476d0dc83982d1de92b`.
These are offline test builds, not deployment packages.

### Persistent-selection source follow-up (2026-12-29)

The pinned image above predates the new durable-selection behavior. The new
source-only target with `GCU_STARTUP_PROFILES=ON` linked within the board's
956 KiB application FLASH and 256 KiB primary SRAM limits; its UF2 SHA-256 is
`c59e1d69b11c71f81f8861fe34a21684f9a736d0f93b947d7939ba8f61d2f5a3`.
This is a build check, not an installation package. Production virtual flash
with startup and host-profile flags passed under ASan/UBSan, including a
missing selected record, a torn global write and a repeated selection with
zero writes. Three Swift shortcut codec/workflow tests passed; the Mac app
compiled. On actual hardware, the boot chord, Power hold duration and durable
save after a full power cycle remain unverified.
The library source change is committed on the personal fork as `cde3deb`;
the parent repository pins that revision.

Before installation, qualify this opt-in record in the owner backup/recovery
package and repeat the exact combined firmware build/reproducibility gate.
After separate flash authorization, physically test each configured chord,
the recovery and pairing combinations, ordinary Switch 2 startup/wake, an HHL
profile switch, disable/re-enable, power-cycle persistence and downgrade.
