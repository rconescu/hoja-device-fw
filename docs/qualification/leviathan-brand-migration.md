# Leviathan v2 brand migration qualification

## Scope and protected baseline

This is a source and distribution identity change, not a controller update.
The pre-migration root revision was `22923f0739aca338bd0448ff3d426cc1f5d7ffee`;
the library revision was `2ecbbdd940d749523d81c397ac0517676e16c749`.
Verified recoverable bundles are retained locally under
`.git/qualification/leviathan-branding/`. The owner-local installed
`1798534805 / 0xB005` diagnostic, original recovery kit, private calibration,
pairing and configuration were not touched. No physical controller command was
issued during this migration.

The supplied v2 kit ZIP has SHA-256
`cc3551707f2ceadacceab2e028db1aba15ca5fda8ccf0137772d7212c2e27cfd`.
Its 94 files are preserved byte-for-byte in the [canonical resource directory](../../apps/HojaConfig/Sources/HojaConfigApple/Resources/Leviathan/),
and [asset-sha256.txt](../brand/asset-sha256.txt) records individual hashes.
The official emblem and outlined wordmark are used without redrawing.

## Compatibility boundary

The Mac app retains bundle ID `com.rconescu.gcuconfig.macos`, executable
`HojaConfigMac`, and its existing user-data domain. The iPhone target retains
`com.rconescu.gcuconfig.ios` and `HojaConfigIOS`. Internal Swift module and C
symbols stay named `Hoja*`/`GCU*`. The hardware model remains GCU-R4K and the
device's compatible USB name remains `GCU 1`. USB/Bluetooth VID/PID, descriptors,
advertisements, UUIDs, HID reports, protocol bytes, flash layout, version order,
backup schemas, settings, updater and ROM recovery were not edited. Prior
qualification evidence and manufacturer licensing remain historical records.
The [brand guide](../brand/leviathan.md) classifies retained identifiers.

The app display name, Finder/Dock icon, window title, About experience,
configuration screens and build output use Leviathan. About shows connected
hardware, Core and Wireless versions where available and states independence
from HandHeldLegend and Nintendo. The approved Jost fonts are process-loaded
for branded headings, with system fonts retained for standard controls. The
SIL Open Font License is bundled. The iPhone icon catalog is validated and
retained for future packaging; there is no standalone iPhone Xcode project.

## Baseline and migration results

| Check | Pre-migration | Post-migration |
| --- | --- | --- |
| RP2040 application image | 434,140 B; SHA-256 `566dafa48c53cff0786b41ad52e75b9f5d6cf7279f022298cc984ff7efe49e79` | Exactly the same 434,140 B and SHA-256 |
| RP2040 application flash / static RAM | 44.35% of 956 KB / 50.01% of 256 KB | Identical linker figures |
| RP2040 bootloader flash / static RAM | 92.58% of 32,512 B / 21.55% of 256 KB | Identical linker figures |
| ESP32 0xB005 bridge | Pinned image SHA-256 `cc60e2b51cb346a74ec716528953878718b190a28862e9ad157172919550e790` | Same pinned image; no ESP32 source or flash layout change |
| Mac Swift tests | Four existing USB lifecycle fixture failures because the virtual device did not answer a face-macro V4 capability probe | Fixture corrected; 60 Mac tests, 5 opt-in physical skips, no failures; 266 Core tests, 1 owner-local skip, no failures; 10 Apple tests, no failures |
| Recovery/installer simulation | Existing | 211 release-preflight tests pass, 5 skips |
| Focused firmware regressions | Existing passing source | WebUSB, report gate, output RGB, programming mode, Grip trace, power, host route, Switch face layout, RGB telemetry and base RGB layout all pass under existing sanitizers and assertions |
| Mac bundle | Existing development bundle approximately 29 MB | Signed development `Leviathan.app` approximately 31 MB, mostly approved art/fonts; no runtime CPU or launch-time measurement was claimed |

The pre-migration Swift failures were reproduced before branding edits. The
fixture now returns the existing V4 capability response; production protocol
code was not changed. The RP2040 source rebuild was byte-identical, which is
stronger evidence than a size-only comparison for this migration. The ESP32
bridge is a pinned verified binary without a tracked ESP32 build source in the
canonical checkout, so it was verified rather than rebuilt. No radio timing or
live controller behavior was inferred from the offline tests.

`scripts/check-leviathan-brand.py` verifies all approved asset hashes, both
Xcode icon catalogs, image dimensions, preserved bundle identity and built app
resources. Xcode 27.3 `actool` compiled both Mac and iPhone catalogs without
warnings for the declared platform versions. `codesign --verify --deep
--strict` and `plutil -lint` pass on the Mac bundle. This is an ad-hoc
development signature; notarization and production signing are separate gates.
The light and dark About previews load the actual approved art and Jost.

An isolated application-upgrade rehearsal used
`scripts/leviathan-app-upgrade.py` against a temporary app with the legacy
visible name and the preserved bundle ID. The tool replaced that app with one
`Leviathan.app`, archived the previous app, and verified the signature. No
user application or preference domain was modified. The script's default mode
is read-only; a real upgrade additionally requires an explicit typed approval.
This rehearsal did not use a production-signed prior release, so a final owner
upgrade check remains necessary.

## Visual review

Existing pre-brand `workspace-*` images in the [screenshot directory](screenshots/)
are the before reference. Reviewed post-brand images include:

- [Overview, light](screenshots/leviathan-workspace-overview-light.png) and [dark](screenshots/leviathan-workspace-overview-dark.png), plus [small](screenshots/leviathan-workspace-overview-small-light.png) and [large](screenshots/leviathan-workspace-overview-large-light.png) widths.
- [Live tester fixture](screenshots/leviathan-workspace-diagnostics-live-simulated.png), [firmware center](screenshots/leviathan-workspace-firmware-connected-simulated.png), [RGB](screenshots/leviathan-workspace-lighting-light.png), [sticks](screenshots/leviathan-workspace-sticks-light.png), and [profiles](screenshots/leviathan-workspace-profiles-light.png).
- [About, light disconnected](screenshots/leviathan-leviathan-about-disconnected-light.png) and [dark connected](screenshots/leviathan-leviathan-about-connected-dark.png).

These are offscreen fixture renders, not a physically connected controller
session. The approved mark is small in the workspace header so the accurate
controller rendering remains central. The lighting preview stays explicitly
distinguished from live physical LED state. The provided Mac icon was checked
at small size. The Mac desktop was not used to replace the installed app.

## Distribution and remaining gates

`scripts/package-leviathan-candidate.py` creates a checksum manifest and
branded names for the unchanged source-built RP2040 image, pinned ESP32 image,
and Mac app. Its output is explicitly an **offline source rehearsal**, not an
installation authorization or recovery replacement. The independently usable
owner-local recovery kit stays separate and unchanged. The new product name
does not make unresolved Switch 2 repeated-wake or Change Grip/Order behavior
release-ready. Physical console acceptance, live app upgrade, signing and
notarization, and the existing private-data/ROM recovery gates remain open.

To roll back source, use the verified pre-migration bundles or the prior Git
commit and rebuild. To roll back an isolated Mac upgrade, restore the previous
app archived by the guarded upgrade tool, keeping the same bundle ID; no data
schema migration is involved. Do not flash a controller as part of branding
rollback. The previously installed firmware pair was never altered.
