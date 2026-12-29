# Native Mac USB saved-profile interchange

The opt-in firmware already provides B6 whole-record snapshots of each of its
four durable HHL profile slots. This increment exposes those snapshots in the
Mac app's USB page without switching profiles or writing settings. The
application's C bridge admits only exact four-byte B6 read requests with a
valid version and slot; mutation commands remain in separate gated paths.

The read workflow starts with a full manufacturer nine-block read, compares
it with the settings snapshot currently shown in the app, reads all four
profile records twice, validates each record checksum, then repeats the
nine-block read. The exported `.hjpf` carries a SHA-256 checksum and binds to
the controller MAC and firmware pair. It is owner-private data. The app
clears a pending archive whenever its settings snapshot changes. A failed,
changed or unsupported response yields no export. A 90-second overall limit
prevents an unresponsive controller from holding the workflow indefinitely.

The restore control accepts only a verified, same-controller and same-firmware
`.hjpf` archive. The owner must first export the current nine-block settings
and current four-profile archives. The chosen destination must be inactive;
cross-slot copies retain its current name. Before the first B7 packet, the
workflow re-reads the nine settings blocks, all saved records and profile
INFO. BEGIN pins the destination's prior CRC and a fresh transaction token.
The firmware stages parts in SRAM, checks the new CRC and commits in its
settings task. The client then reads the restored record twice and all four
records again, requiring every other slot and the ordinary settings to stay
unchanged. The B7 transport gate admits only exact BEGIN, PART, COMMIT and
ABORT packet shapes. Any failure after BEGIN is treated as an uncertain
outcome; the app requires fresh reads instead of automatic retry.

Qualification on 2026-12-29:

- `swift test --filter USBReadWorkflowTests --filter USBBridgeGateTests`: 13
  core and 9 bridge tests passed. New stateful cases cover a full padded USB
  export, record mutation between passes, invalid padding, stale settings and
  a settings change during the read. The restore case covers an inactive-slot
  durable write, stale preflight, active-slot refusal and a lost COMMIT reply.
- `swift test`: Mac 24 tests (5 physical cases skipped), Core 198 (1 owner
  package case skipped), Apple 6; zero failures.
- A later Mac-client test also passed: an installed-style firmware without B6
  rejects the saved-profile read without a settings write or export. The full
  suite was not repeated after adding that test alone.
- `./build-mac-app.sh`: release bundle built and ad hoc signature verified.
- The production B6 handler and `.hjpf` codec already had separate source and
  virtual-controller tests; this change adds the previously missing Mac USB
  path. Those unchanged tests were not repeated.

**Physical boundary:** installed RP2040 1798534803 lacks B6/B7. The Mac GUI
export/restore, long transfer timing and profile persistence must be tested
on an authorized compatible firmware later. The export does not back up all
pairing records and is not a firmware recovery image. No physical device
write was performed.
