# FW-01 recovery rebaseline and open physical gate

The protected reference pair is RP2040 `1798360006` and ESP32 `0xB005` at
the last read-only physical verification. The pair has not been rechecked
on 2026-12-28 because macOS USB inventory does not currently show the GCU.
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
The owner package's `SHA256SUMS` SHA-256 is
`ebd5014f0d340b9beebb72c21308840f6f35cb7fff428e607e1b1940d7dd7be6`.
These tests are simulation, source and offline package checks, not
target-binary emulation or a physical restore.

**FW-01 status: blocked on physical qualification.** With the same identified
controller, obtain a fresh private
capture and independently verify RP2040 BOOTSEL and ESP32 ROM return to
normal operation. A consented changed-sector private top-area restoration,
full readback, reboot, nine-block comparison and legitimate pairing/host
record verification must pass before enabling `hosts-v1` migration. A
nonbooting RP2040 can still require board-button access. No persistent flash
write is authorized by this package or by this report.
