# Mac controller studio: source and visual qualification

This is a macOS application change. It does not alter the installed
`1798534803 / 0xB005` firmware pair, controller settings, calibration, pairing,
or the staged source-only `1798534804` diagnostic.

## Hardware and artwork

The front drawing is original SwiftUI vector artwork based on the owner's
privately supplied turquoise GC Ultimate V1 front photo. The source photo is
not in this repository. The default appearance approximates its teal shell,
white stick caps, gray D-pad and face buttons, four center buttons, Power
button, and Power indicator. The owner can select a locally stored shell,
stick, face-button, D-pad, center-button, and shoulder-button appearance.
Shoulder and rear views are explicitly marked schematic until independent
references are available.

The seven official shell names come from HHL's
[GC Ultimate V1 shell kit](https://handheldlegend.com/products/gc-ultimate-shell-kit).
Colors are display approximations, not manufacturer pigment values. Custom
color and translucent previews are labeled user appearances, never official
variants. Appearance preferences stay in macOS user defaults and do not
write controller configuration.

The six editable light groups match `rp2040/gcu_1/main.c`: left-stick ring,
A, B, X, Y and Power indicator. The C-stick, D-pad and triggers have no
independent LED group. The front view allows direct selection of controls and
links to the existing mapping, calibration, lighting or automation editor.
The D-pad has four separate hit targets. A selection stays active across Mac
navigation; supported face and digital selections narrow the existing Switch
mapping form, and digital selections preselect their exact input slot. The
board maps its physical L/R shoulder buttons to firmware ZL/ZR inputs, so the
studio's ZL/ZR selection opens the matching manufacturer input slots. The
analog triggers, HOME, Capture and Power are not offered as native remaps;
their other applicable editors remain accessible.
The saved manufacturer RGB palette can be edited group by group after a
current private settings backup. The existing guarded save and two-readback
verification flow is reused. Other palette entries, all reserved RGB bytes,
and the other eight configuration blocks are preserved.

The lighting scenes simulate context using the production rule selector's
profile, condition, group, priority and first-tie behavior. They use verified
optional rules only after those rules are read. The preview does not claim
to show the live hardware state. Manufacturer player and notification LEDs
can override a background rule. Breathing is a visual estimate. There is no
live input overlay because the installed firmware exposes no verified native
app input stream.

## Qualification and limits

The offscreen render test generates front, shoulder, rear and unlit front
appearance screenshots in `docs/qualification/screenshots/`, including a
light-background view for comparison with the owner's photo. Source tests
check official-versus-custom shells, the exact physical LED groups, preview
bounds, firmware rule precedence/profile matching, and one-group-only RGB
palette edits with all unrelated settings unchanged.

The full Swift suite passed 132 core tests (one optional owner-local skip)
and three Apple tests. After a palette-preservation adjustment, the seven
affected core tests and the artwork render test passed again. The controller
selection, digital/face mapping and artwork tests also passed after the
controller-centric handoff change. The signed release Mac app build passed
its signature and plist checks. The Mac was
locked during development, so
offscreen artwork rendering is **not** a full interactive window review.
When a user session is available, inspect both light/dark window layouts,
smallest supported window size, selection hit targets, VoiceOver labels,
connected and disconnected states, actual controller RGB values, saved
palette persistence, and coexistence with the official HHL application.
No controller firmware or settings write was performed for this change.
