# Optional startup profile shortcuts

This is an offline source increment. The installed RP2040 diagnostic and ESP32
`0xB005` are untouched. No owner-facing firmware package includes this option.

`GCU_STARTUP_PROFILES=ON` adds Capture + exactly one of Up, Right, Down or Left
at startup. Each direction can be disabled or assigned to one of the four
existing saved profiles. L + Plus and R + Plus are checked first for recovery;
Plus pairing, Minus, HOME, the other face buttons and multiple D-pad directions
block shortcut selection. A + Power may still start the controller in Switch
mode. When a shortcut selects a profile, its D-pad direction is removed from
mode selection, while the profile is loaded before mapper and radio setup.
No flash write occurs because of a startup chord. The previous manual profile
remains the durable default unless the user explicitly switches it.
The edit command refuses to write while a temporary startup or host-selected
profile is active; first return to the saved manual profile in the official
profile workflow. This avoids saving mixed global/profile settings under the
wrong active index.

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

Before installation, qualify this opt-in record in the owner backup/recovery
package and repeat the exact combined firmware build/reproducibility gate.
After separate flash authorization, physically test each configured chord,
the recovery and pairing combinations, ordinary Switch 2 startup/wake, an HHL
profile switch, disable/re-enable, power-cycle persistence and downgrade.
