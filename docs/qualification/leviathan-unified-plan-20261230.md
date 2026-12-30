# Leviathan 4805 to 4807 unified package rehearsal

The owner-local package
`GCU-R4K-Local/Leviathan-Integrated-Plan-1798534807-gfm2-cancel`
binds the protected `1798534805 / 0xB005` diagnostic, original
`1752900969 / 0xA02C` recovery pair, and corrected `1798534807 / 0xB005`
source image. It contains the pinned 4805 rollback BIN/UF2, all three ESP32
segments, 4807 BIN/UF2, the Mac application archive, the existing guarded
installer source and ROM utility. The standalone recovery kit remains a
separate owner-local directory. No private calibration or pairing bytes were
copied into the package; its compatibility manifest references the existing
owner-local private backups and their hashes.

The package is a **read-only offline rehearsal, not an installation release**.
The reviewed 4807 image enables `hosts-v1`, RGB rules, turbo and B5 sequences.
The unified installer deliberately rejects a 4805-to-4807 plan because full
private host-record restoration has not passed physical qualification. Its
`--execute` route also rejects before USB access. The historical configuration
snapshot referenced by the compatibility manifest is not a fresh prewrite
backup. The normal firmware and private controller state were untouched.

Offline checks on 2026-12-30:

- All 55 files in the package `SHA256SUMS` passed. The compatibility preflight
  verified three pair descriptions, the 4807 UF2/BIN relationship, protected
  bootloader hashes, 2,480 recovery-kit files, private calibration manifest
  and nine historical configuration-block files.
- The exact packaged `Installer.command` returned the expected host-record
  blocker for 4805 to 4807. Its `--execute` invocation returned the separate
  execution-disabled gate. A read-only interrupted-stage plan identified the
  pinned 4805 RP2040 rollback image and marked automatic rollback unavailable.
- The Mac's trusted launcher digests match the package. Eight focused Mac
  installer-plan tests passed against this actual owner-local package,
  including a successful 4805-to-original **plan only** and the intentional
  4805-to-4807 rejection. The installer/preflight regression suite passed 217
  tests with five optional skips. No hardware command was sent.
- The release Mac app embeds its pinned libusb with macOS 14.0 minimum; the
  executable also reports macOS 14.0 and links the bundled framework through
  `@executable_path`. A Swift debug-test linker warning came from the host's
  newer Homebrew libusb, not the bundled release framework. This check does
  not establish physical launch or notarized distribution.

The next release gate is the coordinated 4805 wake and Change Grip/Order
physical session, followed by full private-record restoration and mixed-pair
recovery qualification. Only an evidenced wake/Grip correction and a fresh
owner-authorized installation plan can advance this image beyond rehearsal.
