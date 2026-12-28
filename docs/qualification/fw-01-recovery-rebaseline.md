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
existing packager test checks that `--capture` is never implicit. The exact
package plan, checksums and full affected release-preflight suite must be
recorded after packaging. These tests are simulation and source checks,
not target-binary emulation or a physical restore.

**Open gate:** with the same identified controller, obtain a fresh private
capture and independently verify RP2040 BOOTSEL and ESP32 ROM return to
normal operation. A consented changed-sector private top-area restoration,
full readback, reboot, nine-block comparison and legitimate pairing/host
record verification must pass before enabling `hosts-v1` migration. A
nonbooting RP2040 can still require board-button access. No persistent flash
write is authorized by this package or by this report.
