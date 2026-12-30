# Leviathan unified package rehearsals

## 4808 firmware with installed Leviathan 0.2.2 app

The owner-local `Leviathan-Integrated-Source-Rehearsal-1798534808-app022`
retains the exact previously built `1798534808 / 0xB005` firmware pair; the
Core BIN SHA-256 remains
`dcfa9696ea9a66dc8b9b05d733515c01f0e9d49990cd613e01747d9e72614ab8`.
It now carries the Apple Development signed Mac app 0.2.2, which was installed
and launched from `/Applications` with read-only USB recognition of the actual
4805/B005 pair. The app source receipt is `dcedde3a`, while the firmware build
receipt remains `19e7449a`; the packager verified that intervening changes
did not alter RP2040 or ESP32 production source. The exact bundled app passed
arm64, bundled-libusb, icon, source-receipt and code-signature checks.

The matching owner-local `Leviathan-Integrated-Plan-1798534808-app022` binds
the original recovery pair, installed 4805 pair and this uninstalled 4808
pair. Its 55 listed files passed SHA-256 verification and its read-only unified
plan passed. The existing host-record and installer execution gates remain
closed. This is a current **offline rehearsal**, not a controller deployment
authorization or a physically accepted release.

Leviathan 0.2.3 subsequently replaced 0.2.2 after a no-write post-launch
Bluetooth access action was added. The owner-local `app023` source rehearsal
and unified plan supersede the `app022` pair for current app testing, while
preserving the same Core BIN digest and ESP32 bridge. The packager verified
the current signed app archive and source receipt; the exact unified plan
verified all 55 package hashes. Execution remains disabled. The observed Mac
CoreBluetooth `.notDetermined` state is still open, and the package does not
claim live BLE configuration or physical 4808 acceptance.

## 4808 same-pair reinstall planning supplement

The owner-local `Leviathan-Integrated-Plan-1798534808-reinstall` binds the
unchanged `1798534808 / 0xB005` firmware bytes (Core BIN SHA-256
`dcfa9696ea9a66dc8b9b05d733515c01f0e9d49990cd613e01747d9e72614ab8`)
to the newly built Leviathan Mac app and installer planner. All 55 package
files passed SHA-256 verification. The exact packaged launcher planned the
installed 4805 pair against itself twice: ordinary selection requested no
processor writes; explicit `--reinstall` requested radio then Core writes
with separate interruption recovery stages. The Mac trusted runner repeated
the same plan successfully. Reinstalling the 4808 pair remains blocked by the
private host-record gate, and `--execute` still stops before hardware access.
The owner launcher requires the separate word `REINSTALL` before showing a
same-pair plan. No controller was accessed or written for this supplement.

This is a **read-only rehearsal**. The installed 4805 pair, private backups
and independent recovery kit remain unchanged. The new source/app/package
binding does not qualify a physical reinstall or clear the Switch 2 wake and
Change Grip/Order gates.

## Earlier 4805 to 4807 rehearsal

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

## Mac 0.2.4 USB diagnostic binding

The owner-local `Leviathan-Integrated-Source-Rehearsal-1798534808-app024`
and `Leviathan-Integrated-Plan-1798534808-app024` bind the **unchanged**
4808 Core BIN (SHA-256
`dcfa9696ea9a66dc8b9b05d733515c01f0e9d49990cd613e01747d9e72614ab8`)
and 0xB005 wireless image to signed Leviathan Mac 0.2.4. The app remains at
its existing bundle ID and was installed in `/Applications` after its 0.2.3
predecessor was archived locally. Its USB-only diagnostic export was exercised
in the running GUI against installed 4805/B005 without a controller write.
The complete Swift suite passed: 61 Mac tests (five opt-in skips), 275 core
tests (two owner-only skips), and 12 Apple rendering tests. Both exact
owner-local packages passed their 6- and 55-entry SHA-256 manifests, and the
unified packager verified the firmware and recovery references. Installer
execution and the host-record transition remain disabled; these are offline
rehearsal artifacts, not an authorized controller installation.

## Mac-only source continuation

The separate owner-local `Leviathan-Integrated-Plan-1798534807-app-provenance`
rehearsal contains the **same** corrected 4807 Core BIN (SHA-256
`60f604de2db2664ba0fcd7c076d6fce82a9eb13eb6b88a2c3914a34e46b5851f`)
and B005 radio. Its Mac app has a newer installer status display and a signed
source-revision receipt. The packager now checks firmware source changes against
the firmware build revision and app source changes against the app receipt
independently. A Mac-only correction therefore need not force a new firmware
image; neither artifact can silently trail its own production source.

The Mac page distinguishes an unqualified host-record restore or execution
route from a corrupt package, and labels its export as a nine-block settings
backup rather than a complete pairing backup. Nine focused Swift installer
tests, three packager tests, the ad hoc signed Mac release build, the full-option
RP2040 build, 55 package SHA-256 checks and the three-pair preflight passed.
The exact packaged 4805-to-4807 plan stopped at the expected host-record gate
before any controller operation. No controller flash or setting write occurred.
The app is not notarized or physically GUI-qualified.

## 4808 host-forget correction

The newer owner-local `Leviathan-Integrated-Plan-1798534808-forget` contains
RP2040 `1798534808` and the unchanged ESP32 `0xB005` bridge. It supersedes
4807 for **offline source review only**; it is neither installed nor authorized
for installation. The correction checks the patched FLOSS bond-forget result
before the manufacturer Switch address and key are cleared. On a storage error
the HHL pair remains for retry; a missing radio bond is accepted as already
forgotten. The optional ID 5 host entry may already have been removed, which
cannot restore wake permission or replace the still-saved HHL pair.

The production callback plus virtual ID 5 flash passed six sanitizer-backed
cases, including a failed ID 5 write, failed radio deletion and retry, absent
or corrupt ID 5, and unsupported host mode. The existing host-route, WebUSB
and 11 patched FLOSS suites passed. Two independent full-option target builds
matched: BIN SHA-256
`dcfa9696ea9a66dc8b9b05d733515c01f0e9d49990cd613e01747d9e72614ab8`;
UF2 SHA-256
`d9db02f653b87c04ecf3c8d20b06bffea61b239122fe9a60e168652abf5ed4b9`.
The image links at 496,652 B application FLASH and 139,752 B primary RAM,
eight FLASH bytes above the previous 4807 source image and no linked-RAM
increase. Runtime cost and physical radio behavior were not measured.

All 55 package hashes, the three-pair preflight, five focused packager tests
and nine exact-package Mac plan tests passed. The actual 4805-to-4808 plan
stopped at the host-record restoration gate; `--execute` stopped at the
separate recovery qualification gate. Neither touched the controller. This
does not qualify nonbooting restoration, HHL physical forget, Switch 2 repeated
wake or Change Grip/Order.

The exact packaged Mac ZIP was also extracted into a disposable directory.
Its archive SHA-256 matched the manifest, paths remained inside the app
archive, the extracted bundle retained the legacy-compatible identifier and
Leviathan display name, its clean source receipt matched the package, required
icon and bundled libusb were present, arm64 was available, and `codesign
--verify --deep --strict` passed. The Mac's exact-package planner test also
recognized the future 4808/B005 pair as a selectable source after a matching
readback. These checks do not establish live USB operation on 4808 or a
notarized distribution signature.

The unified rehearsal packager now repeats this exact archived-app check on
every 4808-or-newer candidate before it creates an output directory. It rejects
unsafe ZIP members, including extraction-path aliases, missing bundle
resources, a changed source receipt or upgrade identity, an absent arm64
executable, an external libusb dependency,
and an invalid bundle signature. The previously packaged 4808 app passed the
new gate. This is a packaging integrity check; the app remains ad hoc signed
and requires distribution signing and notarization before a general release.
