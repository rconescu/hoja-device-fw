# GCU-R4K optional-record preservation

## Defect and scope

The RP2040 record HAL previously sized its ID table from the turbo and face
sequence build flags: 9, 10 or 11 entries. In a later build with either flag
off, `record_hal_init()` ignored valid records for the disabled feature.
`_record_hal_free_sector()` could then select a sector holding that feature's
newest record for an unrelated settings save. Re-enabling the feature after
such a save would find the record missing. This is a source-level rollback
risk; no loss of the owner's data has been observed.

The GCU board now fixes its record schema at IDs 0–10 regardless of optional
feature flags. This does not enable turbo or face sequences, change any
record bytes, move a flash region or write flash merely by booting. Valid
records for disabled features remain protected during other saves. The
GCU's 12-sector pool still has one sector beyond the 11 newest records for
copy-on-write. Other boards keep their previous compile-time ID counts.
The pinned library change is `3efae4b1b749d62142dc305b538664d8a55107b8`.

## Qualification

`sh tests/gcu-qualification/record-pool/run.sh` compiles the production
RP2040 record HAL against virtual flash with AddressSanitizer and
UndefinedBehaviorSanitizer. It seeds valid turbo and face records as a prior
feature-enabled build would, then boots a feature-disabled build, performs
repeated settings writes, reboots and checks both records. It also fills all
11 IDs and verifies a settings update and reboot retain every other ID.
Before the fix, the test failed after the first settings save; after the
fix, it passes. The stateful production-handler virtual builds with both
features off and both features on pass a settings-startup smoke check.
Default and turbo-plus-face RP2040 target builds
pass with the same fixed layout. All tests use synthetic flash, not the
owner's controller.
The pinned official HHL Gamepad Config app also passed its 21
browser-to-production-handler checks against the combined optional virtual
controller. Those checks include calibration, profiles, backup/restore,
failed saves, torn writes and 64 saves across record-pool wrap followed by a
restart. This is manufacturer-app interoperability in a virtual USB
environment; it does not establish physical app compatibility.

With `SOURCE_DATE_EPOCH=1798360011`, the default UF2 SHA-256 is
`ab774b568f7093aada06376202d775617b59f1842189950483a4ba67df5d7e7a`;
the turbo-plus-face UF2 SHA-256 is
`704cd3e403b8bcf374fc035ef3f2ae66152574ff94b240e18630a02a77f713b4`.
These are distinct source-only build artifacts, not installation packages.

The actual installed firmware and owner settings were not modified. An
eventual firmware installation still requires the normal private backup,
recovery preflight and separate authorization. No physical validation of
record preservation has yet been performed.
