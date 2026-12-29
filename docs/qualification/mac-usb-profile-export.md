# Native Mac USB saved-profile export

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

Qualification on 2026-12-29:

- `swift test --filter USBReadWorkflowTests --filter USBBridgeGateTests`: 12
  core and 8 bridge tests passed. New stateful cases cover a full padded USB
  export, record mutation between passes, invalid padding, stale settings and
  a settings change during the read. No fixture sends a settings write.
- `swift test`: exit 0; all enabled suites passed. Physical USB cases skipped
  when the optional test switch is absent.
- `./build-mac-app.sh`: release bundle built and ad hoc signature verified.
- The production B6 handler and `.hjpf` codec already had separate source and
  virtual-controller tests; this change adds the previously missing Mac USB
  path. Those unchanged tests were not repeated.

**Physical boundary:** installed RP2040 1798534803 lacks B6. The Mac GUI
export, long transfer timing and profile persistence must be tested on an
authorized compatible firmware later. The export does not back up all pairing
records and is not a firmware recovery image. No device write was performed.
