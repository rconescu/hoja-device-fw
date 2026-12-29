# GC Ultimate macOS configuration UI: visual qualification

**Status:** archival sidebar-era visual evidence. The current controller-centric
window is represented by the `workspace-*.png` renders in
[`screenshots/`](screenshots/), including minimum, typical and large window
sizes. The latest minimum-width header with the physical-input picker is
captured [here](screenshots/mac-live-pick-small-light.png). The source and
running-app visual increment was qualified; live Bluetooth
configuration remains unverified. No controller firmware or settings were
written for this work.

A full-window [simulated live diagnostics render](screenshots/workspace-diagnostics-live-simulated.png)
shows a pressed face button, D-pad direction, trigger travel, displaced stick
and a requested LED frame while preserving the three-region layout. The
render is a simulated input state, not physical GUI qualification.
The [connected firmware workspace](screenshots/workspace-firmware-connected-simulated.png)
uses a stateful virtual USB capture through the production Mac client. Its
displayed version values are fixture data, not the owner's installed pair.

At the time of this capture, the existing SwiftUI app and its shared configuration codecs remained in place.
The macOS window now has one native sidebar: Overview, Controls, Sticks,
Lighting, Consoles, Profiles, Automation, Data, Diagnostics and Firmware.
The former long form is filtered into those pages. Detailed safety guidance
is available through **Show guidance**; write confirmations retain their
full warnings. Saved-profile editing is folded under **Saved profile tools**.
The joystick response preview follows the firmware's exponent curve, and
the RGB draft has a live color swatch. The face mapping preview updates from
the existing guarded editor after a verified backup is loaded.

The official [8BitDo Ultimate Software support page](https://support.8bitdo.com/ultimate/ultimate-bluetooth-controller.html)
was reviewed for its task grouping around mapping, sticks, triggers,
vibration and profiles. This app uses original SwiftUI controls, navigation,
colors and graphics; no 8BitDo artwork or layout was copied.

## Evidence

| Check | Result |
| --- | --- |
| Release app bundle, Info.plist and local signature | Pass: `sh apps/HojaConfig/build-mac-app.sh` |
| Shared configuration tests | 127 core tests, one existing owner-local skip, zero failures |
| Apple client tests | Two tests, zero failures |
| Running-app screens | Visually inspected all ten sidebar pages, including the firmware and independent-recovery entry points. Main labels no longer clip and navigation resets the page scroll position. |
| Saved visual evidence | [Overview](screenshots/mac-overview-dark.png), [Sticks](screenshots/mac-sticks-dark.png) and [Lighting](screenshots/mac-lighting-dark.png) in dark appearance. |
| Additional screen captures | [Controls](screenshots/mac-controls-dark.png) and [Consoles](screenshots/mac-consoles-dark.png). The remaining pages were inspected in the running app but their screenshot capture was interrupted when the Mac locked. |
| Progressive disclosure | **Show guidance** reveals the longer explanations. **Saved profile tools** expands to show the existing rename, copy and restore controls. |
| Appearance | Light and dark modes were selected in the running app and inspected on Overview, Sticks and Lighting. Appearance was returned to **System** afterward. |
| Attached hardware | macOS still enumerated `GCU 1` over normal USB. No ROM entry or flash write was performed. |

The current app reports Bluetooth **unavailable** on this Mac, so the
connected controller could not be used for a live CoreBluetooth configuration
round trip. The optional authenticated configuration service also remains
uninstalled on the protected firmware pair. Control editing, calibration,
profile saves and wireless diagnostics therefore retain their prior
production-handler and Swift test evidence, not new physical acceptance.
The firmware page's package picker and guided launcher were visually reviewed
but were not used to start an update.

Further app work should follow the firmware priority: verify Bluetooth
permissions and the optional service on an authorized integrated firmware
pair, then exercise guarded edits and a package-plan read with the exact
owner kit. The standalone recovery kit remains independent of the app.
