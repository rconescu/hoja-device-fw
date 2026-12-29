# FW-01 recovery rebaseline and open physical gate

The protected reference pair is RP2040 `1798360006` and ESP32 `0xB005`.
On 2026-12-28 macOS enumerated `GCU 1` and the production USB reader verified
that pair and two identical reads of all nine active settings blocks.
Historical RP2040 BOOTSEL and ESP32 ROM entry checks remain evidence of
entry, not of full private-data restoration after a failed release.

The new `gcu-closed-case-snapshot.py` uses the existing checked owner kit,
installed-pair manifest, nine-block production configuration reader and
HOJA USB updater. It rejects wrong pair, bootloader drift, inconsistent
top-area reads, incomplete data, existing output and a public checkout as
the destination. Its only update-mode operations are aligned reads followed
by volatile reboot. It verifies normal-mode versions and blocks after the
capture. The owner launcher verifies its own package and the recovery kit
before invoking the script; a no-argument launch is plan-only.

Focused tests cover double reads, changed top data, incomplete reads, bad
bootloader, atomic owner-only publication and destination rejection. The
packager test checks that `--capture` is never implicit. On 2026-12-28 the
affected release-preflight suite passed **118 tests with one existing skip**;
the focused capture and packager files passed 4 and 9 tests. The exact
45-file owner package at
`GCU-R4K-Local/GCU-R4K-Enhancement-Installed-Hotfix-1798360005` was rebuilt
from device commit `4273bb431efd77c804e6e257f1c4885accd57878`.
`shasum -a 256 -c SHA256SUMS` verified all 45 package files, the packaged
`PrivateClosedCaseCapture.command` completed its no-argument plan, and the
referenced 2,480-file recovery kit and installed-pair references verified.
The initial owner package's `SHA256SUMS` SHA-256 was
`ebd5014f0d340b9beebb72c21308840f6f35cb7fff428e607e1b1940d7dd7be6`.
These tests are simulation, source and offline package checks, not
target-binary emulation or a physical restore.

The first live closed-case capture double-read the installed bootloader and
64 KiB private top area, saved an owner-only snapshot, then returned the
controller to normal USB. Its immediate post-reboot check ran before USB
enumeration completed and exited with a transient device-not-found error.
A subsequent read-only check verified both versions and nine blocks; the
saved snapshot and top-area SHA-256 verified. The captured 64 KiB top area
matches the private pre-`0006` installation image byte for byte, and all nine
active blocks match the pre-install snapshot. The older original calibration
backup is a different calibration state; keep both private copies. A bounded
normal-USB reconnect retry now addresses the observed tool defect, with a
test that still fails immediately on a firmware identity mismatch. The
affected suite passed 119 tests with one existing owner-package skip after
this correction. This fix has not required another physical capture.

The first capture retained the installed bootloader's SHA-256 but not its
32 KiB image. The capture tool now saves those already double-read bytes in
an owner-only file with a SHA-256 sidecar and verifies disk readback before
publishing the snapshot. The ROM/top-area verifier checks the image and
receipt hash when present while accepting the existing private capture that
has only the hash. Five focused capture tests and three ROM/top-area tests
pass, including changed and missing bootloader files. This source change
does not retroactively add bytes to the existing capture; a new read-only,
closed-case capture is needed when the controller is next connected to the
Mac. No physical controller operation or flash write occurred for this change.

The connected `GCU 1` then matched `1798360006 / 0xB005` and all nine blocks
matched the earlier private capture. A second closed-case capture saved the
exact 32 KiB installed bootloader and 64 KiB private top area in the owner-only
`GCU-R4K-Local/Private Recovery Capture 1798360006 20261228 Boot Bytes`.
The bootloader SHA-256 matches the prior readback
`ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48`.
The capture published successfully and the controller returned to normal
`1798360006 / 0xB005` with all nine blocks unchanged. Its final automatic
readback initially reported a transient macOS `no langid` descriptor error
during re-enumeration; a subsequent normal-USB read and the new private-file
verifier both passed. The post-reboot retry now treats that exact transient
descriptor error like the existing not-yet-enumerated case, with a 15-second
bound and immediate failure on identity or data mismatch. The focused capture
tests pass. No flash write was requested or performed.

The packaged `ClosedCaseESP32.command probe` also passed on the installed
`0006 / B005` pair. It switched normal USB through the RP2040 application to
the onboard CH340, received an ESP32 ROM flash-ID response without a write,
then returned to normal USB on the same Mac port after the owner power cycle.
The RP2040 version and all nine blocks still matched. This verifies the
closed-case, **application-dependent** radio route, not independent ESP32 ROM
access after a dead RP2040 application.

The installed firmware's USB `GAMEPAD_CMD_RESET_TO_ROM_BOOTLOADER` was then
exercised without opening the case. The RP2040 ROM appeared, a read-only
private record check found a valid own-identity native pairing record and a
matching active Classic host, `picotool reboot -a` returned to the running
application, and both firmware versions were reverified. The prior private
native-enrollment reference did not match the current record; the record
remained valid and matched the active Classic host. No pairing address or key
was printed or published. This physically verifies **software entry and exit**
from RP2040 ROM, not application-independent entry after a failed boot.

A separate checksummed owner-package tool, `PrivateClosedCaseROMTop.command`,
then completed a full-area test on the same installed pair. It entered RP2040
ROM through the working USB application, twice read all 64 KiB of the private
top area with pinned picotool, matched the fresh owner-only capture byte for
byte, rebooted the ROM to normal firmware and reverified both versions and
all nine settings blocks. No flash erase or write command exists in this
probe. The affected recovery suite passed 122 tests with one existing skip;
the exact 48-file package, default plan and packaged interrupted-restore
simulation passed. The remaining unqualified step is an authorized changed-
sector restore and readback, not ROM read access through a working app.

Owner policy is closed-case for every booting controller. If it boots but USB
does not communicate, diagnose the USB connection and software state before
considering any hardware path.
The current owner recovery kit's original hardware-button guide is retained
with its historical checksums as the nonbooting last resort; the active
closed-case package guide and roadmap supersede it for normal operation.

The earlier 45-file owner package was rebuilt from tool commit `0d481bc` with the
normal-USB retry fix and closed-case owner guide. Its then-current `SHA256SUMS`
SHA-256 is
`c95da04391e611836b767bc63c7edee986b04a26c1f18c44e04368923c9738b6`.
All package checksums, the plan-only capture launcher, exact installed-pair
preflight and packaged interrupted-restore simulation passed. This new
package build was not used for a second physical capture; the first saved
capture was verified independently after the GCU returned to normal USB.

The superseding 48-file owner package was rebuilt from tool commit `6452b5a`
with the full-area ROM probe and updated closed-case guide. Its
`SHA256SUMS` SHA-256 is
`3c2fbd462f04bd7f4e571aa5c1834e0a467b10b8f5d64e729c6d5d3370eaed9a`.
Every package file verified; the packaged plan-only ROM command and exact
packaged interrupted-restore simulation passed. The physical full-area probe
used the prior 48-file build from `bfe8b73`; the only later source changes
were documentation. No second physical probe was needed.

The historical unified installer's `--execute` route was disabled after audit:
its execution backend asked for SW15/SW14/SW16 even though the source
application had to be running for the preflight. Plan-only use remains.
The affected release-preflight suite passed 123 tests with one existing skip,
including a command-line test that rejects legacy execution before any
manifest or USB access. Closed-case execution for a future integrated pair
still needs a reviewed implementation and separate physical write approval.
The then-current 48-file owner package was rebuilt from tool commit `f8500aa` and
its `SHA256SUMS` SHA-256 is
`5bb3f4bd8523f7b0d35c9358bd2e2458587521b1a06c581b856e424a6194630e`.
Every file, the plan-only ROM command and the exact packaged interrupted-
restore simulation passed again. The exact packaged `Installer.command`
also rejected `--execute` before touching USB. The installed controller was
not flashed.

The read-only pair-transition planner and failure guidance now select the
software-entered ROM routes for a booting controller. They distinguish that
application-dependent access from independent recovery after a nonbooting
failure. The affected release-preflight suite passed 125 tests with one
existing skip. This corrects instructions only; it does not enable the
historical installer's disabled execution backend or qualify a flash write.
The exact 48-file package was rebuilt from tool commit `bbe07d5` with
`SHA256SUMS` SHA-256
`9dc053fab782e442a41299232e0f161b4f928029e1fd29051fa7c44e892262d0`.
Its full checksums, RP2040-only and two-processor read-only plans, plan-only
ROM probe and interrupted-restore simulation passed. No live USB operation
was needed for these planner changes.

The first 49-file package adds the closed-case RP2040 application image
validator and manifest prewrite gate. Its checksum and qualification details
are in [the app-image evidence](closed-case-app-image.md). The older package
hashes above remain historical checkpoints. No live write or restore was
performed for the validator work.

The subsequent [closed-case pair backend](closed-case-pair-backend.md) replaces
hidden-button prompts in source with software ROM entry and protected HOJA
application updates. Unified execution remains disabled pending generic
resume and mixed-pair recovery. Its exact package and tests are recorded in
that evidence note; the installed controller was not flashed.

The later [2026-12-28 closed-case session](closed-case-physical-20261228.md)
physically reached the HOJA updater by physical L shoulder + Plus and the
ESP32 ROM by physical R shoulder + Plus. A RAM-only watchdog expiry also
reached the installed HOJA updater and returned to unchanged normal firmware.
The L-chord tool's immediate reboot needed a second software reboot after
button release; its corrected release-confirmed probe subsequently passed
entry, protected double-read and normal return in one run. These
routes all depend on a booting RP2040 application or installed bootloader.

The production RP2040 `record_hal.c` and `console_hosts.c` now share an
ASan/UBSan flash-simulation test. It saves a two-console host database with
synthetic identities, overwrites only the modeled application region,
reinitializes the record pool as a new application would, and verifies the
host database still loads byte for byte. A write interrupted inside the host
payload fails CRC validation and keeps the prior whole record. If the header
and complete payload were written but the unused sector tail was not, the
record remains valid by design; the test checks that boundary explicitly.
`sh tests/gcu-qualification/record-pool/run.sh` passes. This is a
production-code storage simulation, **not** execution of the updater or a
physical private-data restore, so the `hosts-v1` installation gate remains
closed.

An owner-only read of the captured top-area layout found no erased sector in
the 12-sector record pool: six sectors hold current records and six hold
older valid generations. A scratch-sector restore trial would therefore
temporarily replace a valid historical record. No such write was attempted;
the physical changed-sector restore still requires a reviewed sequence and
separate owner authorization. The public evidence records counts only, with
no pairing or calibration bytes.

A second read-only layout check found that all six older sectors belong to
two record IDs with four valid generations each. A one-sector trial could
therefore select an older generation while leaving the current copy and at
least two other historical copies of that ID intact. This is a **planning
property of the 2026-12-28 capture**, not authority to write or proof of
recovery. Before any consented trial, double-read the live top area, require
an exact match to a fresh owner-only capture, and recompute the newest-record
and fallback counts. Abort if the layout changed, the proposed sector is
current, or no other valid fallback remains. The trial must end with the
existing bounded restore, full ROM readback, normal boot and nine-block and
pairing comparison. No private record payload is published here.

The isolated [stale-sector planner](../../scripts/gcu-private-sector-trial.py)
and bounded ROM adapter now model that trial without a hardware write. Eight
planner/sequence tests and the extended backend/entry tests cover exact-byte
mutation/restoration, denied consent, wrong flash ID, changed live data,
interrupted first and second writes, and no implicit retry. The verified
owner capture satisfies the planner without exposing record bytes. The
closed-case launcher defaults to a non-writing package plan and refuses both
`--trial` and `--restore` before ROM entry when the private flash-ID receipt is absent. That
receipt was absent before the physical 2026-12-29 binding. A separate `--bind`
route now
performs the required ROM double-read and RAM-only flash-ID check, writes the
receipt only to the owner-local backup directory, then verifies normal USB.
Its source tests and physical binding pass. A separately authorized
one-sector write/readback/exact-restore trial then passed, followed by full
64 KiB comparison and unchanged normal firmware and nine settings blocks.
See the [physical session](closed-case-binding-20261229.md). No firmware image
was installed.

**FW-01 status: bounded application-dependent restoration passed; full
recovery gate open.** The current USB backup and radio ROM probe passed. The
2026-12-29 consented changed-sector private trial passed exact restore, full
64 KiB readback, reboot, and nine-block comparison. A physical interrupted
write, independent restoration after a nonbooting RP2040, and legitimate
pairing/host-record migration still require evidence before `hosts-v1`
installation. A nonbooting RP2040 can still require board-button access.
The completed trial does not authorize another persistent flash write.
