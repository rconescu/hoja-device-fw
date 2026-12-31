# Opt-in V5 face-sequence configuration, offline checkpoint

The frozen 1798534809 physical candidate has `GCU_FACE_SEQUENCE_V5=OFF`.
This source checkpoint adds an opt-in B5/version-5 transaction; it has not
changed or been installed on the GCU-R4K. The manufacturer configuration
blocks, pairing record, USB descriptors and ESP32 image are unchanged.

## Wire contract

The existing B5/version-1..4 read and write commands remain available for
legacy records. V5 adds these commands on the same vendor transport; the BLE
mutation path requires its established authentication. All multibyte fields
are little endian.

| Operation | Request | Reply |
| --- | --- | --- |
| META (2) | `B5 05 02` | `B5 05 02 status length:u16 crc32:u32` |
| CHUNK (3) | `B5 05 03 part` | `B5 05 03 status part count crc32:u32 data[count]` |
| BEGIN (4) | `B5 05 04 token:u32 oldLength:u16 oldCRC:u32 newLength:u16 newCRC:u32` | `B5 05 04 status next token:u32` |
| PART (5) | `B5 05 05 token:u32 part count data[count]` | Same 9-byte acknowledgement shape |
| COMMIT (6), CANCEL (7) | `B5 05 op token:u32` | Same 9-byte acknowledgement shape |

Chunks carry at most 32 bytes. The nonzero token and USB/BLE session bind a
single staged transaction. BEGIN compares the previously read length and CRC;
COMMIT verifies complete chunk ordering, whole-record CRC and the production
mode-specific input policy. The settings task writes one whole record and
acknowledges only after durable readback. A lost acknowledgement is uncertain:
the client must re-read META and all chunks instead of retrying blindly.
Legacy V4 writes are disabled as soon as V5 is durably present, including
when a write result was lost. A normal reboot loads the committed V5 bank.

META status 0 means a valid V5 record, 1 a valid V1..4 record, and 2 no
record. Unknown or invalid versions return a storage error and cannot be
overwritten by this editor. This interface does not expose private pairing
keys or calibration data.

## Qualification and limits

The sanitizer host suite passes 8/8 tests. The V5 test covers metadata,
chunk reconstruction, exact no-op writes, stale comparisons, checksum and
policy rejection, cancellation, session loss, transaction expiry, interrupted
flash, uncertain durable success, V4 overwrite protection and future-version
rejection. The full RP2040 target build with V5 enabled passes recovery-symbol
and resource-budget gates: 505,724 flash bytes and 143,792 linked RAM bytes.
The comparable V5-off 4809 build uses 494,348 flash bytes and 137,684 linked
RAM bytes. These figures are linked resources, not measured peak stack or
runtime power use.

The Mac USB read gate now admits V4 reads and V5 metadata/chunk snapshots; its
V4 mutation gate accepts the existing button-trigger format. A typed Mac-side
V5 record codec validates profile, mode-specific output indices, protected
system buttons, opposing D-pad directions, duration limits, duplicate triggers
and legacy-record collisions. The Swift and production C fixture agree on the
264-byte record and CRC32 `EB268198`; sanitizer and focused Swift tests pass.
The Mac core and USB bridge now have a separate guarded V5 write workflow:
it rechecks the exported private V5 archive and manufacturer settings, stages
one complete record, accepts the settings-task COMMIT acknowledgement, reads
the durable record twice and verifies unchanged settings. A missing or invalid
reply is reported as uncertain and is never retried automatically. Stateful
transport tests cover a successful commit, the maximum 1,020-byte record,
stale backup, rejected commit, no-op rejection, post-commit record/settings
drift and lost COMMIT acknowledgement. The Mac editor exposes guarded
V5-to-V5 assignment editing for supported hardware modes. It requires both
private exports, validates the entire replacement record, and presents a final
write confirmation; no physical V5 write has been performed. The Mac app uses
two matching V5 snapshots, checks unchanged manufacturer settings before and
after, and exports an SHA-256-protected `H5SQ` private archive bound to the
controller MAC and firmware pair. Same-device, same-firmware V5 archive
restore is exposed only after both current private exports and exact record
validation. Ordinary editor writes reject any legacy-sequence change. A
separate archive-bound restore transaction may replace the complete record;
the guarded writer rechecks live state before BEGIN. A stateful Mac-core USB
test verifies legacy replacement, wrong-device and unsupported-mode rejection,
and the production C configuration test verifies a durable V5-to-V5 commit
with changed legacy bytes. Legacy-to-V5
migration UI and physical playback remain unqualified. The
V5 source is not eligible for release or physical installation until those
gates are closed. No source-side test proves recovery after a nonbooting app.
The Mac parser's two focused tests and the stateful USB export test pass;
the latter exercises padded transfers, two record passes, stale settings
rejection and a torn second pass through the production read workflow.

The source-only migration workflow can now stage the first V5 record from a
valid V1-V4 record or an empty slot. It uses the firmware's exact old-record
length and CRC from two matching V5 metadata reads, compares a fresh two-pass
legacy backup with the owner's exported copy, preserves all four legacy
values, and rechecks manufacturer settings before and after the transaction.
The firmware's existing C transaction test already covers legacy-to-V5 and
empty-slot commits. Stateful Mac tests cover both paths and a changed
metadata CRC. The Mac app now offers a read-only V5 migration probe after the
owner exports current private settings and legacy macro archives. Only firmware
that answers V5 META with a valid legacy or empty status enables the first
mode-specific assignment editor. Explicit confirmation invokes the production
migration workflow, which repeats source checks before its first write and
verifies the resulting V5 record twice. The 364-case Swift suite passed after
the probe and editor integration. No physical migration has been performed;
private recovery and owner acceptance remain required. The installed 4805 and
consolidated 4810 candidate do not enable V5 mutation.

The production V5 player is now linked into the existing sanitizer-backed
report-serializer fixtures for Switch, XInput, GameCube, Slippi, SNES, N64,
SInput and all three Wii layouts. The player emits a mode-specific B/East
output that reaches each production input adapter and packet encoder while a
system HOME/Start output remains intact. The N64 case also converts a V5
analog stick output through production N64 scaling and suppresses its trigger
button. All eight report-serializer executables pass. These fixtures inject
the player's mapped output before serialization; they do not execute the
complete mapper, report scheduler, transport or physical console. Those
integration and physical boundaries remain open. No V5 source was enabled in
the 4810 release image.

Build reproduction uses `scripts/build-gcu-v1.sh` with the pinned Pico SDK,
FLOSS patches and `GCU_FACE_SEQUENCE_V5=ON`. The script resolves its build
directory to a physical path so macOS `/tmp` and `/private/tmp` do not disagree
over the generated bootloader binary dependency.
