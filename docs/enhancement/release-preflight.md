# Unified firmware-pair installer qualification

The closed-case ESP32 helper's application-dependent entry command now has a
production-settings virtual-controller regression: a stale WebUSB session and
a dongle request cause no reboot, while a current wired request sets the
baseband-update boot flag and requests one reboot. The focused test and the
existing gamepad-command virtual test pass under ASan/UBSan. This verifies
command admission in linked source, not the RP2040 USB mux, ESP32 ROM entry,
or a physical return to normal operation on installed `1798360006`.

The guided installer now compares optional RGB, turbo and face-sequence
settings again after the target pair boots when both source and target expose
the record. The existing prewrite comparison remains in place. A changed
record stops at the configuration stage before physical acceptance is reported;
it never triggers automatic rollback. Older targets that cannot read an
optional record remain covered by the private top-flash backup and the
record-capacity downgrade gate. The focused transition test includes a
postwrite change fault; all 109 release-preflight tests pass (one optional
owner-local package test skipped). This is source-only qualification. The
installer's private `hosts-v1` restore gate and physical ROM-write gate remain
closed.
The exact owner-local 35-file qualification package at
`GCU-R4K-Local/GCU-R4K-Enhancement-Qualification-6aa3665` passed its bundled
`Installer.command` checksum check and plan-only launch for the protected
`1798360006 / 0xB005` pair to the original pair. Its `SHA256SUMS` SHA-256 is
`c5963c71c624aa6e415af7c4fb1c860f4247e89f6b2382bc71a15c975c3b6873`.
The manifest declares no optional records for that installed pair, so this
package run verifies packaging and the plan, while the fault-injected source
test verifies the new optional postwrite comparison. The 2.5 MB package is
ignored, owner-local evidence, not a deployment candidate.

GCU-04 adds a checked, read-only `RecoveryPlan.command` to the standalone
enhancement package. Given the exact source pair, target pair and failed stage,
it lists which source processor images may need an independent ROM restoration.
The transition runner now treats a failed ESP32 or RP2040 write as potentially
partial, including an interrupted first write, and refuses an invalid target
optional-record declaration before contacting hardware. A source-extracted
fake-flash recovery chain exercises interrupted radio and RP2040 writes, target
version failure, source-pair rollback and private top-area restoration. These
are protocol and adapter simulations, not physical ROM or target-binary tests.
The `hosts-v1` installation gate remains closed pending physical top-area
restoration qualification. See [the recovery map](recovery-plan.md).

The guided installer now also examines its fresh, twice-read private ROM
top-area backup for an ID 5 host-record header before starting the radio ROM
helper. It refuses a transition if that header exists, including when the
record is torn or has an invalid checksum. It repeats the check before either
processor's write confirmation. This catches a private host database that an
older or incorrect manifest omitted. The 101-test release-preflight suite
passes, including valid, malformed and torn host records. This is a source-only
fail-closed guard; it does not restore host data or open the `hosts-v1` gate.
The guard now also rejects a damaged header whose ID 5 field remains, or a
damaged ID whose payload still begins with the host-record magic. Those cases
were missed by the earlier exact-header check even though private host data
could still be present. The new negative control failed before the guard
change; the 103-test source preflight suite now passes (one optional package
test skipped). This signature check is deliberately conservative and cannot
identify a record whose header ID and payload magic are both destroyed. It
does not open the physical `hosts-v1` restore gate.
An ignored owner-local qualification package,
`GCU-R4K-Local/GCU-R4K-Enhancement-Guard-c2aa693`, was built from committed
device source `c2aa693` with the existing 1798360006 compatibility manifest.
Its 35 packaged files passed the exact `Installer.command` checksum and
plan-only launch; `SHA256SUMS` SHA-256 is
`c207a1a481e00daebb5a1930ae9953533cae23ef6be755c8764c0a951d956f60`.
The packaged guard rejected synthetic damaged-ID and damaged-magic records.
The plan reported no controller operation. This package reuses existing image
references and is qualification evidence, not a new deployment candidate.

## Optional-record rollback capacity

A newer GCU image can retain opaque turbo (ID 9) and face-sequence (ID 10)
records even when those features are off. An older image with a shorter record
table can then erase those records during an unrelated settings save. The
compatibility manifest may now declare `record_id_count` (9, 10 or 11) for an
RP2040 pair. Without it, the planner assumes only the minimum implied by the
pair's declared optional features; an empty legacy declaration means 9. A
source pair that declares turbo or face sequences cannot transition to a
target whose declared capacity is too small. The transition runner repeats
that check before contacting hardware.

The installer also checks the fresh private 64 KiB BOOTSEL backup for ID 9 or
10 fields, including damaged headers. It blocks a target that would treat any
such sector as free, even if the source manifest did not declare that latent
record. It repeats the check before each processor's write prompt. This
blocks unsafe downgrades; it does not erase, migrate or restore optional data.
`record_id_count` is release metadata asserted by the packager, not a value
the verifier can derive from a UF2, so new image manifests require source
review. The host-record restore gate remains separate and closed.
The 108-test release-preflight suite passes with one optional package skip.
An ignored 35-file qualification package at
`GCU-R4K-Local/GCU-R4K-Enhancement-Rollback-Guard-57b2513` passes its exact
checksum and plan-only launcher; `SHA256SUMS` SHA-256 is
`6d214a2fdedb29b0b2d9e67f87ec2fa59ca041fc28b4bba8e1d6bbdeca6987c5`.
Its current-pair-to-original plan reports target ID count 9 and requests no
controller operation. The packaged scanner rejects a synthetic latent ID 10
record for that target. This package is qualification evidence, not an
installation of a new firmware image.
Source commit `75977c0` produced the separate ignored owner-local
`GCU-R4K-Enhancement-Guard-75977c0` qualification package. Its 35 files
passed the exact `Installer.command` checksum check; `SHA256SUMS` hashes to
`9b56dddff3e486bdb4029e7f0e2d96e40da63c6d32d91db93de7cc9385c8a4c4`.
The launcher returned a plan-only transition with no controller operation.
That manifest names an older image pair and is not a deployment candidate for
the current `1798360006 / 0xB005` installation.

The source-only top-area recovery backend now has a bounded flash-ID probe for
future backup-to-board binding. It verifies the pinned `picotool` and libusb,
the mounted BOOTSEL ROM and the recorded USB bus/port/address, runs only
`picotool info -d`, accepts one nonzero/non-erased 64-bit flash ID, and checks
that the ROM is still mounted at the same address afterward. Fifteen focused
backend tests pass, including missing/duplicate IDs, changed address and a
write-phase refusal. The pinned picotool obtains this ID by uploading and
executing a small program in volatile SRAM to issue the external flash's
read-unique-ID command; it is **not** an immutable-ROM-only `READ` operation.
The probe has not run on the owner's controller, and no private backup receipt
or restore check yet uses it. It does not lift the `hosts-v1` gate. The
[Raspberry Pi SDK](https://www.raspberrypi.com/documentation/pico-sdk/high_level.html)
describes the external flash ID as the RP2040 board identifier.

The source-only private top-flash adapter now limits each pinned `picotool` process to 90 seconds and the macOS BOOTSEL-volume unmount to 15 seconds. A timed-out write revokes remaining sector authorization; the owner must inspect the controller and restart with fresh consent. The pinned picotool 2.3.1 `help save` and `help load` output confirms the adapter's range, absolute BIN offset, update and verify arguments. This is command-line qualification, not physical ROM restoration or an exclusive USB claim.

The source verifier [`gcu-release-preflight.py`](../../scripts/gcu-release-preflight.py) is read-only. It validates a versioned compatibility manifest for the GCU-R4K, exact RP2040 UF2 span and SHA-256, all three ESP32 flash segments and offsets, the 2,480-file standalone recovery kit, the private calibration archive and all nine active private configuration blocks. An optional `--device-readonly PAIR_NAME` checks the attached controller's two version reports and reads those nine blocks twice.

The guided installer's ESP32 command builder now requires the verified recovery kit to present exactly one `write_flash` operation, the reviewed keep-mode/keep-frequency/keep-size flags and the three expected segment offsets before substituting manifest-verified images. A changed or extra command tail stops before any image is selected. The focused release-preflight suite passes 70 tests, including malformed-command injection. This does not qualify a physical radio write or lift the private `hosts-v1` gate.

Source revision `30b83b6` produced the separate ignored owner-local `GCU-R4K-Enhancement-Qualification-30b83b6` package. The package copied 29 pinned installer files; its `SHA256SUMS` hashes to `188af66b989baa19ae8aff606f9e753564551175b60692f8336d8c6bc50aa2d8`. The exact bundled `Installer.command` verified all 29 checksums and returned a plan-only installed-to-original transition with `automatic_execution_available: false` and no controller operation. This package is an offline qualification artifact; it contains no enhancement deployment pair.

The optional enhancement records ID 8 for RGB rules, ID 9 for face-button turbo and ID 10 for face sequences are outside the installed pair's nine-block snapshot. The compatibility manifest can declare `optional_records` for **every** pair, using either `rgb-v1` (rules only) or `rgb-v2` (rules and lighting threshold), then `turbo-v1` and `sequence-v1` in that order. Both RGB declarations together are rejected. When the selected source pair declares a record, the guided installer reads it twice and creates a private checked `.gcrb`, `.gctb` or `.gcsq` file beside the nine blocks before entering either ROM. It rereads declared records after ROM preflight and stops before any flash write if they changed or an extension did not answer. The installed pair's existing manifest has no such declaration and remains valid. Separate [RGB](../../scripts/gcu-rgb-settings.py), [turbo](../../scripts/gcu-turbo-settings.py) and [sequence](../../scripts/gcu-sequence-settings.py) helpers can compare and explicitly restore backed-up records after owner authorization. This extension passed host fault-injection and format checks; physical optional-record reads and restores remain unverified. No optional-feature image is approved for installation.

The manifest verifier now permits omitted `optional_records` only for the exact pinned original and protected installed image hashes. Every new pair must declare the field, including an empty list when it uses no optional records. This closes a route where a future enhancement pair could silently skip private-record backup by omitting the field from every pair. The exact owner-local two-pair manifest still verifies, and the focused suite passes 46 tests.

The protected installed pair does not declare ID 10. The `sequence-v1` path passes source-level failure injection but has not read or written a physical controller.

The versioned ID 5 multi-host database may contain private pairing keys. A future pair that enables it must declare `hosts-v1` in `optional_records`. The manifest verifier recognizes that declaration, but the planner and transition runner currently refuse installation **to or from** such a pair. There is no qualified private host-database backup/restore path yet. This fail-closed gate prevents the installer from presenting a multi-host release as recoverable by its nine-block backup. The installed pair declares no optional host record. A controlled private ROM flash backup and restore design remains an open engineering task.

A read-only offline inspector now parses a private 48 KiB RP2040 record-pool dump from flash offset `0xF0000`. It follows the production record header, CRC and newest-whole-sequence rules, then validates the ID 5 host record without printing addresses or keys. Synthetic torn, duplicate-address, invalid-newest and absent-record cases pass. The inspector does not capture flash, restore records or lift the installer gate.

A ROM-only reader now has an offline-tested PICOBOOT `READ` command stream for the entire 64 KiB top flash area, including the 48 KiB record pool and four reserved sectors that can hold manufacturer settings and Bluetooth pairing state. It requires two identical reads, exact USB bus/port matching, recovery-kit libusb hash verification and private file creation with mode `0600`. The `PrivateTopBackup.command` launcher verifies both the installer and recovery kit before invoking it. The fake bulk-link test checks all sixteen sector addresses, short-read failure and OUT completion transfers matching Raspberry Pi picotool's source. The USB interface claim, actual ROM reads, encrypted/offline archive handling and any restore transaction remain unverified. The tool does not exit BOOTSEL automatically; it is not a replacement for the standalone recovery guide. No device was accessed in this development step.

The write-free `PrivateTopRestorePlan.command` compares a SHA-256-checked private backup with a second private 64 KiB ROM snapshot. It reports only sector offsets and current/backup digests, with `writes_enabled: false`. Synthetic first/last-sector differences, no-op, wrong-hash and wrong-size cases pass. This is a review aid, not a restoration program; the `hosts-v1` installer gate remains closed until an application-independent, physically qualified restore transaction and a complete private snapshot exist.

A separate source-only restoration state machine now checks a private 64 KiB backup hash before opening ROM, requires two matching current ROM reads, requests owner consent, writes only changed whole sectors through an abstract backend, checks each sector and then rereads the entire top area twice. It does not retry or reboot after failures. Fault injection covers wrong topology, changing live contents, declined consent, interrupted first write, corrupt readback and no-op restoration. The source-only backend below has not been physically qualified or packaged for an owner. Exclusive ROM access and complete physical restoration still gate a future `hosts-v1` installation.

A source-only picotool backend now supplies that interface. It requires hashes for the pinned Apple Silicon picotool binary and libusb, the mounted RP2040 ROM drive, one ROM device on the recorded USB bus/port, and rechecks the device address and utility hashes before each operation. It saves only the top 64 KiB or one sector, and its `load -u -v` call is restricted to one consented 4 KiB top-area sector at a time. After typed consent it uses macOS `diskutil unmount` on the BOOTSEL volume before authorizing a write; each later operation fails if the volume remounts. No-op restoration leaves the volume mounted. It removes a sector from the authorized set before attempting a write and revokes the rest of the transaction on a failed command or short ROM read. A fake picotool and ROM device exercised the bounded two-sector restore, wrong or changing topology, denied consent, failed unmount, unexpected remount, changed utility, failed command, short read and out-of-range write. A simulated interrupted second-sector write then resumed through a fresh backend with separate consent and restored only the remaining sector. The focused suite passes 60 tests. ROM USB topology alone does not prove board identity, so the owner must also confirm the GCU-R4K. The backend module has no direct executable entry point and is **not in the owner kit**. This unmount check does not provide an OS-level exclusive USB lock; real ROM USB qualification, interruption/restart tests against a practical emulator and an owner-visible restoration guide remain before the multi-host installation gate may be lifted.

The source-only [`gcu-top-restore-experimental.py`](../../scripts/gcu-top-restore-experimental.py)
now binds the checked private backup, typed GCU-R4K board confirmation, pinned
picotool backend and bounded state machine into one entry point. It requires
`--execute-private-restore`, an owner-only backup file, its exact lowercase
SHA-256, the recorded USB bus/port path, pinned utility hashes and the
backend's separate sector-write phrase. It does not package or enable this
operation in the owner recovery kit or unified installer. An injected fake ROM
exercised a two-sector restore and rejection before opening ROM for missing
execution flag, wrong digest, loose file permissions, invalid topology,
declined board confirmation, symlink and short backup. The focused release
suite passes 63 tests. No physical write or ROM read was made; actual USB
exclusivity and an owner-usable restore workflow remain unqualified, so the
`hosts-v1` installer gate remains closed.

The ROM backup helper now writes an adjacent owner-only `.sha256` file
atomically with each fresh private 64 KiB capture. The guided installer checks
both files before processor consent, and the separately gated restore launcher
can read the sidecar instead of requiring a checksum copied from a terminal
log. A missing, changed or broadly readable sidecar stops before any write.
The 85-test release-preflight suite passes. This improves owner recovery
bookkeeping but does not bind the raw backup to a device identity, qualify a
physical ROM write or lift the `hosts-v1` transition gate.

As a second ROM transport, Raspberry Pi's [picotool](https://github.com/raspberrypi/picotool) 2.3.1 was built from pinned source commit `2041936441b48a3cc53ae3da9e805229fe8f4e18` for Apple Silicon with USB support. A separate ignored owner-local `Picotool-Qualification-2.3.1` folder contains the locally signed binary, adjacent recovery-kit libusb, licenses and checksum list; `SHA256SUMS` hashes to `46fa937622e97e26b6b817ca612d5a3b00ff436f72372bf0d653a5b1106c9487`. Its `version` and `help save/load` commands ran without internet or a device, its Mach-O dependencies resolve to the adjacent libusb and macOS system libraries, and code-signature verification passed. Picotool's documented ranged save/load and verify commands offer a supported route for a future complete top-area recovery workflow. They have not been run on the GCU-R4K; no flash-changing command is enabled by the project installer. The custom Python ROM reader also gained a full saved-file disk hash readback before reporting success.

The working compatibility manifest is owner-local at `GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json` and is ignored by Git. It names the exact installed `1798120004 / 0xB005` pair and original `1752900969 / 0xA02C` pair. Its private backup references and contents stay outside public repositories. From the project root, run:

```sh
python3 scripts/gcu-release-preflight.py \
  --package-root GCU-R4K-Local \
  --manifest GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json
```

For physical read-only version/configuration checks, use the recovery kit's bundled Python and append `--device-readonly installed-1798120004-b005`. This requires the controller in normal USB mode on the Mac; it does not enter a bootloader.

[`gcu-config-snapshot.py`](../../scripts/gcu-config-snapshot.py) prepares a fresh private pre-install backup from the same read-only WebUSB path. It verifies the exact package first, requires the selected source firmware pair, reads all nine blocks twice, writes owner-only files to a new Mac directory and verifies every file digest. It sends no controller write or save command. It rejects a destination inside the public checkout unless it is under the ignored owner-local package. For example:

```sh
python3 scripts/gcu-config-snapshot.py \
  --package-root GCU-R4K-Local \
  --manifest GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json \
  --source-pair installed-1798120004-b005 \
  --output 'GCU-R4K-Local/Private Preinstall Snapshot'
```

The script has not yet been run against the physical controller. The existing kit's stock metadata layout differs from the bridge layout; the read-only preflight now uses the correct product identity and radio-version offset for either pinned pair. Host tests exercise both layouts without USB hardware.

The read-only [`gcu-release-plan.py`](../../scripts/gcu-release-plan.py) additionally shows a processor-specific ordered transition after verifying the same bundle. For example:

```sh
python3 scripts/gcu-release-plan.py \
  --package-root GCU-R4K-Local \
  --manifest GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json \
  --from-pair installed-1798120004-b005 \
  --to-pair original-1752900969-a02c
```

It compares exact image hashes, omits unchanged processor writes, and places backup and independent recovery verification before any requested write. Failure recovery is separated under `on_failure` so it is never mistaken for a normal installation step. The result expressly says `automatic_execution_available: false`; its write stages are instructions, not executable flash operations. The exact local manifest currently lists only the installed and original pairs.

The separate [`gcu-unified-installer.py`](../../scripts/gcu-unified-installer.py) executes that plan only with `--execute`. It requires a new owner-only nine-block snapshot, read-only checks of both independent ROM paths, same-port ROM verification, a fresh ESP32 flash-ID probe, and separate exact typed consent before the ESP32 and RP2040 writes. The ESP32 path uses the verified kit's esptool command with images from the compatibility manifest and requires all three post-write digests. The RP2040 path rechecks the exact UF2, uses the verified kit's BOOTSEL transfer, then requires both running firmware versions and all nine configuration blocks to match. Failed or interrupted stages stop with stage-specific recovery guidance. There is no automatic rollback.

[`package-gcu-unified-installer.py`](../../scripts/package-gcu-unified-installer.py) copies only committed public installer source to an existing ignored owner-local package folder; `--output` selects a separate direct child of `GCU-R4K-Local`. The folder's `Installer.command` verifies its checksums and source-revision receipt before loading the bundled offline Python runtime. The source packager also includes `TurboSettings.command`, `RGBSettings.command`, `SequenceSettings.command` and the independent optional-record helpers. A separately named qualification package is used so the existing owner package stays intact. The launchers reference the firmware, private backups and 2,480-file recovery kit under the same `GCU-R4K-Local` parent. A plan-only invocation is:

```sh
'GCU-R4K-Local/GCU-R4K-Enhancement/Installer.command' \
  --from-pair installed-1798120004-b005 \
  --to-pair original-1752900969-a02c
```

An actual installation additionally needs `--execute --private-backup 'GCU-R4K-Local/<new private folder>'` and an owner at the controller. **Do not run execution mode for this source trial.** It has not been exercised on physical hardware; the hidden SW15/SW14 and SW16 buttons remain necessary for its independent ROM preflight and recovery. It is not a closed-shell installer. The protected `1798120004 / 0xB005` pair has not been rewritten.

Before an enhancement pair can be offered for installation, its exact image hashes, source revisions and recovery route must be added to the manifest and qualified. The executable adapter also needs physical trials of the full original-pair restoration path, including interrupted writes, before it is owner-ready. Offline checksum verification is an integrity check, not a cryptographic proof of who produced an image.

## Isolated optional-settings package trial

The committed packager at device revision `d8ddce2` produced a separate owner-local directory `GCU-R4K-Local/GCU-R4K-Enhancement-Qualification-d8ddce2`. Its `SHA256SUMS` has SHA-256 `fcaadf2e820aa877802a9323cee1a39f4c6f2d58e23277890df76d3853d7c641`; all ten listed files passed `shasum -a 256 -c`. The source receipt identifies device `d8ddce2`, library `525e99c` and the unchanged recovery manifest `29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377`. `TurboSettings.command verify` accepted a synthetic checksummed `.gctb` backup through the bundled offline Python. `Installer.command` produced the expected installed-to-original plan and `automatic_execution_available: false`, without a controller operation. The original `GCU-R4K-Enhancement` owner package was not overwritten. No turbo firmware image or physical backup/restore is present in this trial; it is not an installation release.

The host test suite checks path traversal, symlinks, digest mismatch, incompatible identity, wrong flash offsets, oversized segments and UF2 span rejection. It also verifies that a modified recovery verifier cannot execute before its own SHA-256 is checked against the already verified recovery manifest. Planner and sequence tests cover two-processor order, separate consent, unchanged-processor omission, a tampered plan, and injected failures at every stage including an interrupted radio transfer and a canceled RP2040 write after a completed radio write. Snapshot tests cover private permissions, output location, integrity failure, incomplete blocks, simulated disk interruption and both stock/bridge metadata layouts. The exact local package's plan-only launcher ran with no USB access. The physical `--device-readonly`, snapshot and installer execution paths remain unrun at this checkpoint.

During the enhancement review, a test revealed that the transition runner rejected declared `sequence-v1` records even though the manifest verifier and backup helper accepted them. The runner now accepts the same ordered record set as the manifest; the full focused suite passes 37 tests. The new `hosts-v1` gate is checked by both planner and runner before any hardware method is called. The corrected owner-local package trial below verified the exact bundled launcher in plan-only mode.

## RGB optional-settings package trial

The committed source at device revision `8d57e7b` and library revision `8748c14` produced `GCU-R4K-Local/GCU-R4K-Enhancement-Qualification-8d57e7b`, a separate ignored owner-local package. Its 12 files passed `shasum -a 256 -c`; the `SHA256SUMS` file has SHA-256 `043f0f78081fb3f68691231467dfa1d76b8416f768dc98e266ba3d97e54565ee`. The bundled `RGBSettings.command verify` accepted a synthetic checksummed empty-rule archive using the offline recovery Python; the synthetic file was removed afterward. `Installer.command` produced the expected installed-to-original plan with `automatic_execution_available: false`. Neither launcher accessed the controller. The protected installed package was not overwritten. This trial contains no RGB-enabled firmware image and is not an installation release.

## Optional-record-aware package trial

Source revision `8348de4` produced the separate owner-local `GCU-R4K-Enhancement-Qualification-8348de4` package. All 12 files passed `shasum -a 256 -c`; its `SHA256SUMS` digest is `528b7ad3613ade877d4e3589ee84028b110dc84328934e48c774facb19320417`. The exact packaged `Installer.command` produced a plan-only installed-to-original transition and reported no optional records for the protected installed pair. The source sequence passed 32 focused tests, including declared optional-record backup and post-ROM consistency, fail-stop before flash on optional failure, and wrong-port USB rejection. This trial did not access the controller and contains no enhancement firmware image. Future pairs must explicitly declare their supported optional records before this mechanism can be exercised physically.

## Face-sequence optional-record package trial

Source revision `efc19d1` produced a separate ignored owner-local `GCU-R4K-Enhancement-Qualification-efc19d1` package without changing the protected owner package. All 14 files passed `shasum -a 256 -c`; `SHA256SUMS` hashes to `b5aecbaab6fc8a96134a2ac759d5b61b518bd044d99c346ba250aab9cc1116a7`. The exact packaged `Installer.command` generated an installed-to-original plan with `automatic_execution_available: false` and no controller operation. The exact `SequenceSettings.command verify` accepted a synthetic checksummed `.gcsq` archive through the bundled offline Python; the synthetic file was removed afterward. The focused release suite passed 35 tests, including three declared optional records, interrupted sequence restoration and prewrite consistency. This package contains no face-sequence-enabled deployment image, and its `sequence-v1` hardware path is untested.

## Corrected transition package trial

Source revision `0a54f90` produced a separate ignored owner-local `GCU-R4K-Enhancement-Qualification-0a54f90` package. All 14 files passed the package-local checksum verification; `SHA256SUMS` hashes to `40d53f3531c8381f8efb5bae6bd1bb2e68172513b9cdcca5d2e807cac0d9e928`. Its exact bundled `Installer.command` verified the package and produced a plan-only installed-to-original transition with no controller operation. The corrected source suite passed 37 tests. A source pair declaring `hosts-v1` remains deliberately blocked at both planning and transition stages; the exact local manifest has no enhancement pair. No processor was written.

## ROM host-pool reader package trial

Source revision `9560330` produced separate ignored owner-local `GCU-R4K-Enhancement-Qualification-9560330`. All 17 files passed package-local SHA-256 verification; `SHA256SUMS` hashes to `3e5fb9cd8deb7c8cb9b5da3947fa24997a2b9771d7600405797dcd4e46ed7dc4`. The exact `HostPoolBackup.command --help` verified both the installer checksum list and the 2,480-file recovery kit, then displayed the bounded ROM read-only parameters without opening USB. That historical trial covered only the 48 KiB record pool. A subsequent source correction expanded the snapshot to include the four reserved top sectors; the earlier package must not be used as a complete private pairing backup. The fake bulk-link and parser suite passed 43 tests. This trial verifies packaging and command startup, not hardware ROM reads, pairing preservation or restore. The multi-host installer gate remains closed.

Source revision `c31d6c2` produced the superseding owner-local `GCU-R4K-Enhancement-Qualification-c31d6c2` package. All 17 files passed package-local checksum verification; `SHA256SUMS` hashes to `945064b0bf78cccad02e6a504f28c715cbf8d110f40520bf14557702f0c0d4ac`. The exact `PrivateTopBackup.command --help` verified the installer and recovery kit, then showed the required bus/port/output arguments without opening USB. The 43 focused tests cover the complete sixteen-sector read stream. No physical ROM read or write has been attempted, and the host-database restore path is still blocked.

Source revision `c01bb47` produced a separate ignored owner-local `GCU-R4K-Enhancement-Qualification-c01bb47` package. All 19 files passed package-local checksum verification; `SHA256SUMS` hashes to `92c93d850913f46c9d4e1dcb08c3fc57a975490d4f2adce58371544ee06dfac0`. The exact bundled `PrivateTopBackup.command --help` and `PrivateTopRestorePlan.command --help` launched after checksum checks without USB access. The focused release-preflight suite passed 45 tests. Neither a private hardware snapshot nor a flash restore was performed.

Source revision `fbcd52a` produced the separate ignored owner-local `GCU-R4K-Enhancement-Qualification-fbcd52a` package with the saved-file readback check. All 19 package files passed checksum verification; `SHA256SUMS` hashes to `f462e8e00597670a7330e5f660bfeab8d6455dfa3a84580486f93593538984a8`. The exact backup and restore-plan launchers passed offline startup checks. This earlier trial contained no new firmware image or authorized flash restore.

Source revision `85c3e3b` produced the superseding owner-local `GCU-R4K-Enhancement-Qualification-85c3e3b` package after the ROM completion-transfer correction. All 19 files passed checksum verification; `SHA256SUMS` hashes to `a4ac5716ae9eb15713795440016db60587801311d4a0a24dde12d6f6cb3283a4`. Both exact launchers passed offline startup checks. Neither ROM USB behavior nor private backup/restore has been physically verified.

Source revision `4d81c9b` produced the latest separate owner-local `GCU-R4K-Enhancement-Qualification-4d81c9b` package with mandatory future-pair declarations. All 19 files passed package-local checksum verification; `SHA256SUMS` hashes to `f3622ac3e2a9d51e40d67813275e53d4776f1e0d57b41df5b481ce33b0fb6ebb`. The exact installed-to-original `Installer.command` returned a plan with no controller operation, and the bundled private backup and restore-plan launchers passed offline startup checks. The package contains the protected and original firmware references only, not an enhancement deployment image.

The source-only guided installer now captures the entire private 64 KiB RP2040 top area by two identical immutable-ROM reads during the prewrite recovery stage. It writes a mode-0600 owner-local file, verifies disk readback and checks its hash again before each processor consent. A failed or unavailable ROM read stops before the RAM radio helper or any flash write. The existing owner package remains unchanged; USB transport, physical read and full top-area restoration are not yet verified. This backup does not lift the `hosts-v1` installer gate.

The separate optional private identity binder matches that backup to three live top-area reads surrounding a picotool volatile-RAM flash-ID probe and writes a mode-0600 receipt outside public source. The guarded restore validates the receipt and checks the attached flash ID before a sector plan and again before consent. The 98-test release-preflight suite covers corrupt receipts, mismatched IDs, consent-phase changes and unchanged legacy backups. The probe has not run on the physical GCU, the receipt is not a signature, and the `hosts-v1` installer gate stays closed. See [private top restoration](private-top-restoration.md).

Device source `d0fae38` produced the separate ignored owner-local `GCU-R4K-Enhancement-Qualification-d0fae38` package. All 35 listed files passed SHA-256 verification; the manifest hash is `492585fca3d181a1ec5786e7e3092eafb0d5000acb82e396ab9fc16dc099e271`. The exact bundled `PrivateTopBindIdentity.command --help` and `PrivateTopRestoreExperimental.command --help` verified package and recovery-kit files and exited without USB access. This package retains only the protected/original firmware references; it is not an enhancement deployment image. Neither its RAM flash-ID probe nor the top-area restore ran on physical hardware.

Device commit `42e44de` and library commit `8cd1c01` produced the separate ignored owner-local `GCU-R4K-Enhancement-Qualification-42e44de` package. All 19 files passed exact package verification; its `SHA256SUMS` SHA-256 is `ce91c694f04ea84da08daac10a80ea8892b97eaf1678f0534dbe5a812036f6ec`. The exact `Installer.command` generated a read-only installed-to-original plan with the mandatory top-area backup stage and reported no controller operation. The exact `PrivateTopBackup.command --help` launched after its package check. The package contains only the pinned installed/original firmware references, not a new enhancement image. No physical ROM read or flash operation occurred.

Device commit `30eb0ad` produced a fresh 29-file ignored owner-local `GCU-R4K-Enhancement-Qualification-30eb0ad` package, preserving all earlier packages. Its `SHA256SUMS` SHA-256 is `1efaf0931ffd09972dce6e8193b5184b1f38a0ce3b6adbf36461d8ea74827847`. The separate `PrivateTopRestoreExperimental.command` now verifies its own file list, the pinned 2,480-file recovery runtime and the bundled picotool/libusb before starting. The exact packaged `--help` check passed with no device action. The 29-file package has only the protected/original firmware references, not an enhancement deployment image; physical top-area read and restore remain unverified.

Device commit `f441019` and library commit `0cbe73b` produced a separate ignored owner-local 31-file `GCU-R4K-Enhancement-Qualification-f441019` package. All 31 listed files passed package-local SHA-256 verification; `SHA256SUMS` hashes to `63a4026e30399aaa16f7de830a413777b6f722346b562270ec85104ac930c818`. The exact bundled `GuidedUpdate.command` verified the package and recovery kit, completed an installed-to-original read-only plan, and exited when Return was entered at the `UPDATE` prompt. The exact independent `Recover.command` displayed its menu and exited on Return. The Swift Mac plan runner passed five cases against this package, and the release-preflight suite passed 78 tests. None of these checks accessed the controller. This package contains only the protected/original firmware references; `hosts-v1` and physical ROM recovery qualification still gate an enhanced installation.
