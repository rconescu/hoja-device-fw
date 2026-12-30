# Leviathan brand usage

The user-supplied **Leviathan Brand Kit v2** is the approved identity. Its
unmodified source files live once in
[`Resources/Leviathan`](../../apps/HojaConfig/Sources/HojaConfigApple/Resources/Leviathan/).
The original ZIP's SHA-256 is
`cc3551707f2ceadacceab2e028db1aba15ca5fda8ccf0137772d7212c2e27cfd`.
This source location supplies the existing Mac application and preserves the
color iPhone icon catalog for the existing, currently out-of-scope iPhone
target. Do not use an earlier emblem or redraw the v2 silhouette.

| Use | Approved source |
| --- | --- |
| App and release identity | Color horizontal logo; outlined `LEVIATHAN` wordmark |
| Light surfaces | `Color/PNG/*-On-Light.png` |
| Dark surfaces | `Color/PNG/*-On-Dark.png` |
| Small secondary marks | Supplied Small and monochrome variants |
| Mac Dock and Finder | `Color/Mac/Leviathan.icns` and its `AppIcon.appiconset` |
| Future iPhone packaging | `Color/iPhone/AppIcon.appiconset` |
| Branded headings | `Type/Jost_700Bold.ttf`; supporting brand text may use Jost Regular |
| Ordinary controls and diagnostics | Apple system typography |

The primary palette is electric cyan `#00EAF2`, midnight navy `#041025`
and white `#FFFFFF`. The supplied light-surface art uses deeper cyan
`#00BACA` for contrast. Keep controller RGB, battery, warning and error
colors semantically separate from brand accents. Jost is supplied under the
SIL Open Font License in `Type/OFL.txt`; the Mac bundle includes that license.

The visible product and Mac app are **Leviathan**. Use **Leviathan Firmware**
for the firmware product, **Leviathan Core** for its RP2040 component,
**Leviathan Wireless** for its ESP32 component, **Leviathan Recovery** for the
existing owner kit and **Leviathan Updater** for the existing guarded update
workflow. These are presentation names; they do not rename protocols,
executables or create new applications. Describe compatible hardware as
**HandHeldLegend GC Ultimate V1 (GCU-R4K)** and state that this project is
independent of HandHeldLegend and Nintendo.

## Compatibility boundary

| Identifier class | Migration rule |
| --- | --- |
| A. User-facing branding | Show Leviathan and the approved art. |
| B. Hardware and manufacturer identity | Keep GCU-R4K, `GCU 1`, HHL and hardware revision where technically accurate. |
| C. Internal implementation | Keep existing target/module names to avoid unnecessary build churn. |
| D. Persistent identity | Keep bundle IDs, backup formats, preference keys and flash record IDs. |
| E. External integration | Keep USB/Bluetooth names, IDs, UUIDs, descriptors, HID reports and updater commands. |
| F. Historical and licensing | Preserve upstream attribution, old evidence and third-party notices. |

The Mac bundle remains `com.rconescu.gcuconfig.macos` and its executable
remains `HojaConfigMac`; the visible bundle is `Leviathan.app`. The iPhone
bundle identifier and executable likewise stay unchanged. These decisions
allow existing preferences, permissions, backups and configuration data to
remain in place. Normal application upgrades must replace the old app with
the same bundle identifier, not install a second independent copy. Controller
USB and Bluetooth identity must not be changed for cosmetic consistency.

The supplied Xcode catalogs are preserved even though the current Mac release
script uses the supplied `.icns` directly. The iPhone target has no standalone
Xcode project in this repository; when one is introduced, select the color
`AppIcon.appiconset` and retain the existing iPhone bundle identifier.
