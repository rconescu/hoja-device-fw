# Leviathan sequential development roadmap — GC Ultimate V1

**Current integrated offline candidate (2026-12-30):** RP2040 `1798534810`
is reproducible from device source `7f80d451` and library `e3ce326`; ESP32
`0xB005` is unchanged. The signed Leviathan Mac app is installed from the same
device revision. Linked wake/Grip models, the actual HHL app against production
virtual handlers, record-pool sanitizer tests and installer preflight pass.
The new owner-local package, fresh ROM private backup, physical boot and one
coordinated console acceptance session remain open. See
[offline evidence](qualification/leviathan-4810-offline.md). The installed
controller remains on `1798534805 / 0xB005`.

The [Leviathan brand guide](brand/leviathan.md) governs visible product
identity. Hardware names and compatibility identifiers in this historical
ledger retain their original spelling. The brand migration changes no
installed controller firmware or settings.

**On-controller mapped shoulder macro source increment (2026-12-30):** While
programming mode is already active, Plus + digital ZL/ZR can arm the existing
bounded V4 recorder for the physical shoulder's mapped Switch L/R output.
It rejects advanced mappings and keeps boot recovery chords separate.
Sanitizer gesture tests, production profile/virtual-flash mapping checks and
two reproducible full-option builds pass. Physical gesture usability remains
separate. Installed 4805 is unchanged. See the
[qualification](qualification/on-controller-shoulder-macro.md) and
[guide](qualification/on-controller-programming-guide.md).

**Original baseband power dispatch correction (2026-12-30):** The shared
transport now honors the original ESP32 baseband's reset and critical-power
codes through existing orderly restart and low-battery warning paths. The
production-source sanitizer test passes; target integration and real PMIC
behavior are separate gates. See [qualification](qualification/baseband-power-command.md).
Installed 4805 is unchanged.

**Face-only cross-mode macro source increment (2026-12-30):** The optional
V3 recorder and V4 face-button sequence can now replay face-only steps in the
six modes with verified shared face slots. Non-face steps and V4 D-pad or
shoulder triggers remain Switch-only.
Production sanitizer/policy tests and two reproducible full-option builds
pass; physical report, cancellation and lighting behavior remain unverified.
See [qualification](qualification/face-macro-cross-mode.md). Installed 4805
is unchanged.

**Disconnected battery timeout source increment (2026-12-30):** An optional
`GID2` extension reuses the manufacturer gamepad reserved bytes and adds a
guarded, battery-only ship timer for disconnected inactivity. It allocates no
new record sector and leaves critical battery and console-sleep behavior
independent. Production-task sanitizer, Mac save/readback and reproducible
full-option target builds pass; physical timing/current and HHL acceptance
remain. See [qualification](qualification/disconnected-timeout.md). Installed
4805 is unchanged.

**Optional Switch macro V4 (2026-12-30):** The existing bounded B5 sequence
can now be triggered by one mapped face, D-pad or L/R input. Its 36-byte
record remains compatible with V1–V3, and the Mac editor/owner backup helper
negotiate V4 without offering it on older firmware. Production C, stateful
Swift and Python tests pass; two full optional source links reproduce at
495,116 B FLASH and 139,740 B RAM. Analog trigger assignment, all-mode
macros and physical qualification remain open. See
[qualification](qualification/switch-macro-v4.md). Installed 4805 is unchanged.
The on-controller recorder now also accepts L + D-pad to assign one V4
sequence and R + D-pad to clear it. Seven sanitizer checks and two matching
full-option builds pass at 495,244 B FLASH and 139,740 B RAM; physical gesture
usability remains unverified.
The settings-core save now resolves a physical programming target through the
current Switch mapping; advanced or analog routes fail without writing. A
production virtual-profile test and seven sanitizer checks pass. The final
two-build source rehearsal links at 495,428 B FLASH and 139,740 B RAM.
The pinned official HHL app also passed 27 virtual production-handler
operations with programming, V4, turbo, RGB and host options enabled; its
save/restart workload retained the V4 record. Live USB acceptance remains open.

**E17 NES/SNES source increment (2026-12-30):** The optional RGB path now
samples the PIO shift register's actual loaded word on each complete console
latch, rather than attributing the CPU's possibly newer queued report. The
unused low padding bit distinguishes SNES from NES; partial clocks do not
publish output. Host ASan/UBSan decoding tests and both target flag states
build. The exact PIO timing and optical response still require physical
qualification before release inclusion. Installed `1798534805` is unchanged.

**E15 temporary USB management increment (2026-12-30):** The Mac USB page
uses the existing manufacturer in-place mode command to change between
Switch Pro and Steam/SInput only, with an exact bridge gate, fresh private
snapshot and runtime preflight, one acknowledged command, and device/version/
settings verification after USB re-enumeration. Command and gate tests, a
stateful Mac-client reconnect lifecycle, and offscreen layout tests pass.
The running-wireless concurrent USB interface
and cold no-button attachment remain unresolved; no device command or flash
write was performed. See [closed-case plan](qualification/automatic-mac-access-preflight.md).

**Switch-only on-controller remapping (2026-12-30):** The opt-in programming
build now accepts Capture plus a physical source for one second, then one
target within three seconds. The settings task writes a single atomic active
profile record through the existing manufacturer input block and board-default
Switch map; reserved controls and other modes are untouched. Gesture tests
pass ASan/UBSan and a stateful production-handler virtual-flash test covers
restart persistence, no-op writes and torn-write rollback. Turbo enable and
disable have separate RGB cues. The [graphical guide](qualification/on-controller-programming-guide.md)
is a development reference; HHL interaction, LED appearance and input timing
need physical qualification. The installed firmware remains unchanged.

**On-controller V3 macro recording (2026-12-30):** The optional programming
build now stages up to eight Switch-safe output steps from an L+face arming
gesture; Capture commits through the existing settings-task record writer,
Minus cancels, and a separate R+face hold clears the profile's one sequence.
The RGB task now renders low-priority programming state and event cues through
the board's configured LED groups; physical visual acceptance remains open.
The production recorder and input-to-settings integration pass
ASan/UBSan, including profile-zero, cancellation, profile-change and failed
storage cases. The combined GCU target links with 449,644 flash bytes and
131,792 RAM bytes. Installed `1798534805 / 0xB005` is unchanged. E18 remains
in progress: complete RGB feedback, remap gestures, a graphical guide and
physical manufacturer coexistence remain. See
[qualification](qualification/on-controller-programming-offline.md).

**Output-reactive RGB source increment (2026-12-29):** E17 now has an
opt-in GCU-R4K implementation for USB, Classic Bluetooth and polled
GameCube/N64 reports, a source-built dongle link-slot path, plus a
capability-gated Mac editor. The renderer
preserves manufacturer lighting and critical status priorities. Host
sanitizers, guarded-save tests, the full Swift suite and target builds pass;
see [offline qualification](qualification/output-reactive-rgb-offline.md).
NES/SNES shift-bus and dongle peer acceptance, physical light/current and
gameplay timing remain open. Installed 1798534805 / 0xB005 is unchanged.
The coordinated Switch 2 wake/Grip diagnostic remains the top physical
priority when the owner is available.

**Optional Switch macro v2 (2026-12-29):** The current Mac editor increment is
complete in source and offline tests. B5 v2 extends the bounded two-face
sequence to safe Switch face, D-pad and shoulder outputs; legacy B5 v1 and
other controller modes retain their behavior. The source-only target build,
production C tests, guarded Mac client tests, version-bound backup tests and
signed Mac bundle pass. A review caught and corrected the digital ZR versus
analog ZL enum gap before publication. See [qualification](qualification/switch-macro-v2.md).
The installed controller is unchanged; live editor/output timing and HHL
coexistence remain physical gates. Firmware reliability now takes priority
over further macOS feature work.

**Automatic wireless host order (2026-12-29):** Existing FLOSS firmware
stores a four-entry Auto-on-battery search order with individual skip bits.
The opt-in GCU build now advertises `AOR1` in public device static bytes
717–720. The native Mac editor reorders the adapter and saved Switch, Wii
and computer hosts, requiring four unique known entries and at least one
enabled destination. It edits only gamepad bytes 48–51 through the guarded
private-backup and final-read transaction; pairing identities stay intact.
The firmware loader rejects corrupt extra flag bits and falls back to its
known order. The production host-route regression and GCU 1 target build
pass; the BIN contains exactly one `GID1AUC1AOR1` public marker (SHA-256
`14d71d507f2e3bd801e89006bbff81ea46bd3f5400f9f863158eb81dc6b109dd`).
Four focused Swift source/stateful USB tests and the signed Mac app build
pass. An offscreen simulated configuration form was reviewed in both
[light](qualification/screenshots/mac-usb-automatic-host-order-light-simulated.png)
and [dark](qualification/screenshots/mac-usb-automatic-host-order-dark-simulated.png)
appearances. These are lower-panel previews, not evidence of a connected
controller or the full window. Physical
console selection, reconnect and GUI save remain open; installed firmware
and settings are untouched.

**Auto-on-USB computer preference (2026-12-29):** The GCU source firmware
already implements byte 52 of the manufacturer gamepad block when Auto-order
v1 is present. The optional build now advertises `AUC1` in public device
static bytes 713–716 only when both XInput and Slippi USB drivers are built.
The Mac editor requires that marker plus the settings version, offers the
four supported computer formats and uses the existing guarded backup/save/
readback transaction. Installed older firmware lacks the marker and keeps
this editor hidden. Selecting Switch Pro may change Mac USB recognition;
A-held reconnect remains the access route. The GCU 1 target build passes,
and its BIN contains exactly one adjacent `GID1AUC1` public marker
(SHA-256 `adfa2b097f0c4d3cfaa06a2d21a5dbe4eadc1030584995cfb6e67ca12253b3f3`).
Focused Swift source and stateful USB tests pass. Physical GUI save remains
open. No installed controller setting was changed.

**Manufacturer browser prompt parity (2026-12-29):** The Mac USB gamepad
settings now read and edit HHL's WebUSB browser notification at byte 36 of
gamepad v0x14. An unknown layout disables the editor; nonzero values read
as on, matching HHL, and edits write canonical 0 or 1.
The edit preserves all other settings and uses the same private-backup,
fresh-read, one-save and final-read workflow as other native USB controls.
It does not disable USB configuration access. Source and stateful USB tests
pass; a physical GUI save/restart check remains open.

**Opt-in RGB idle timer (2026-12-29):** The optional source firmware can
recognize `GID1` in the eleven reserved manufacturer gamepad bytes and use a
validated 1–10 minute RGB inactivity timer. Blank reserved bytes gain a
five-minute marker in RAM only; foreign nonblank bytes are preserved. The
Mac editor appears only when both the public `GID1` capability and a valid
settings marker are read from compatible firmware,
and saves through the existing nine-block guarded transaction. The installed
controller and the prior five-minute default are unchanged. This feature
does not set controller shutdown, powered standby or battery cutoff. The
standalone C layout/policy test, five focused Swift tests, signed Mac app
build and GCU 1 target build pass (candidate BIN SHA-256
`11e613f5105d68d9d768cce94364b6d890be1e7a8a553e88a44ca5b429a22073`).
HHL round trip, power draw and physical behavior remain release gates.

**Manufacturer runtime status in Mac diagnostics (2026-12-29):** The Mac USB
page can request the existing GAMEPAD_CMD_STATUS and display the active
transport, controller mode, input-hold state, tournament lock and reports
sent per second in the current USB-accessible mode. The read-only gate accepts only
the exact status command. The first sample may be zero; read again after one
second. This is an internal sent-report count, not end-to-end input latency
or radio gameplay delivery confirmation. Parser, command gate and stateful Mac client
tests pass; physical Mac GUI acceptance remains.

**Legacy host readback and guarded forget (2026-12-29):** The Mac Saved
Consoles page shows whether manufacturer settings hold a Switch, Steam, Wii or
dongle address without showing it. It mirrors the FLOSS empty-address check.
A stored address is not proof of a working bond. Source review confirmed that
the nine-block `.hjb2` export does **not** contain the separate Switch link key,
radio bond, native Switch 2 pairing record or all optional host records. A
deliberately destructive, confirmed Forget control uses the manufacturer
command only after a fresh export and recheck, then verifies the address and
all nine blocks. For the dongle, it checks the separate public static address
before and after; this address is not in the nine-block backup. A lost
acknowledgment is never retried. It cannot verify or restore a deleted radio
bond; re-pairing may be necessary. The independent
private recovery kit remains the full preservation route. USB client and
stateful simulator tests pass; physical GUI operation remains untested.

**Manufacturer Switch display colors (2026-12-29):** The native USB settings
page now edits the four manufacturer gamepad colors displayed by a Switch:
body, buttons, left grip and right grip. It shows visual swatches, reads the
exact HHL block, preserves every other byte (including private device MAC and
pairing-related fields), and uses the existing fresh-backup guarded save and
readback workflow. The pinned official HHL source, target C field layout and
Switch output producers agree on these fields. Core tests, a C layout check,
an [offscreen USB settings render](qualification/screenshots/mac-usb-switch-menu-colors-simulated.png)
and signed Mac app build pass. The installed
controller was not changed; physical GUI save/restart acceptance remains.

**Portable profile subset (2026-12-29):** The Mac USB profile page now offers
a small `.hjpp` appearance-and-feel preset for same-firmware, same-hardware
GC Ultimate V1 controllers. It is derived from the existing double-read
private profile archive, and can be merged into one inactive destination slot
through the existing guarded B7 restore. The portable file carries only
validated stick tuning, motion sensitivity/mask, haptic strength, and six
RGB colors/effect fields. It excludes the source MAC, pairing, physical stick
calibration, mappings, profile name and unknown/reserved bytes. A production
schema layout check and cross-controller merge/privacy tests pass. The
installed firmware lacks B6/B7 and no physical write or app GUI restore was
performed. Full cross-device mappings remain an open, separately validated
profile-interchange gap.

**Shared Mac USB controller identity (2026-12-29):** A read-only "Read USB"
action is now visible below the controller on every page. The title area
shows exact RP2040/ESP32 versions after the existing double-pass settings
capture. The firmware center receives the same USB client as the controller
workspace, preventing separate page-local snapshots. A stateful virtual USB
capture, offscreen connected firmware render and signed release app build
pass. No physical setting was changed.

**Power-policy inventory correction (2026-12-29):** The Mac matrix now has 59
rows. Configurable inactivity and powered-standby policy were omitted even
though requested. Source inspection found a fixed five-minute idle lighting
timer and board-specific standby timing, with no persisted optional policy
or Mac read/write interface. This remains unimplemented firmware/software
work, not a hardware limitation. Any eventual settings must leave battery
shutdown and ship mode independent and need physical current measurement.

**Mac connected-state visual QA (2026-12-29):** A full 1180×760 offscreen
Diagnostics workspace now renders simulated A/D-pad presses, trigger travel,
stick motion and a controller-requested LED frame. It differs from an idle
render, retains the centered controller and horizontal navigation, and was
visually reviewed. This is not an actual device GUI test.

**Mac firmware source matching (2026-12-29):** The package chooser no longer
preselects a false current pair when USB readback finds a version combination
missing from the chosen package. It shows an unmatched state and disables the
read-only plan until a package containing that exact pair is chosen. The
selection helper and Mac page render pass targeted tests. This does not
enable the unified installer's unqualified write path or alter the controller.

**Mac live physical selection (2026-12-29):** The controller-centric header
adds an opt-in, 20-second USB "Pick by pressing" action. The same guarded
live-input transport feeds a small edge detector: it waits for neutral,
rejects chords and protected HOME/Power inputs, and selects the photographed
control on one new press or trigger travel beyond half range. The picker
publishes each raw sample while active; the ordinary tester remains throttled.
It then stops the monitor. Control selection does
not write configuration. Targeted core tests and workspace renders pass;
physical Mac-app confirmation is still required.

**Mac USB face-sequence editor (2026-12-29):** The native USB page now uses the
shared visual face-step controls to edit one of profiles 2–4 on firmware that
exposes B5. It requires fresh exported manufacturer settings and `.gcsq`
backups, rechecks both over USB, sends one exact-gated B5 SET, checks its
acknowledgement, then double-reads all four sequences and manufacturer settings.
The first profile cannot be edited, system buttons are unavailable and lost
acknowledgements stop with an uncertain outcome. Production bridge gate,
stateful protocol and Mac-client tests pass. This optional feature is absent
from installed `1798534803`, and the GUI save/restart lifecycle is physically
unqualified. No controller setting was changed during development.

**Mac USB face-sequence backup (2026-12-29):** The native USB page now reads
the existing opt-in B5 face-sequence record for all four profiles twice through
an exact read-only packet gate. It checks USB padding, parses the production
record format, verifies that both passes agree, and rechecks the nine-block
settings snapshot before exporting the existing checksum-protected `.gcsq`
archive. It fails closed on an unsupported firmware, changed record, changed
settings or malformed reply. Core, bridge and stateful Mac-client tests pass.
The installed diagnostic does not expose B5; this is not a physical read. The
guarded USB sequence editor is documented above. The controller firmware and
settings were untouched.

**Mac face-sequence editor (2026-12-29):** The existing opt-in face-only
automation workflow now has visual A/B/X/Y output controls for each step, a
duration slider, step reordering and a proportional sequence timeline. A blank
step is a pause.
It retains the production eight-step/two-second validation, exported private
backup gate, single write and double readback. An offscreen render test covers
active output versus pause (see the [simulated editor preview](qualification/screenshots/mac-face-sequence-editor-simulated.png)); this does not add arbitrary-button macros or
physically qualify the editor. The installed controller and its settings were
not changed.

**Mac USB RGB group colors (2026-12-29):** The hardware-qualified USB
settings page now exposes the existing six-group palette with native color
pickers only when the hardware reports the GCU-R4K group names in their expected
order. It reuses the shared RGB block editor and the fresh-backup guarded
restore transaction, preserving the other 26 palette entries and reserved
bytes. The [offscreen preview](qualification/screenshots/mac-usb-rgb-groups-simulated.png)
shows a synthetic fitted GCU; it is not live optical feedback. Core palette
tests and the Mac render test pass. A physical GUI edit, readback and restart
remain open. No controller setting was changed.

**Mac manufacturer per-mode reset (2026-12-29):** The USB mapping page can
request the firmware's own default for one selected mode after a fresh private
settings export and explicit confirmation. An isolated C packet gate rejects
DEFAULT_ALL and every unrelated command. The workflow checks the exact
preflight archive, command acknowledgement, two input-block reads, that only
the selected 180-byte profile (and Wii version marker) changed, SAVE_ALL
acknowledgement, then two complete final settings passes bound to the same
device and firmware pair. An already-default mode skips the flash save.
Stateful USB simulation and packet-gate tests pass; the controller has not
received this command from the Mac app, so GUI and power-cycle persistence
remain unqualified.

**Mac per-mode mapper capability gate (2026-12-29):** The USB mapper now
recognizes the production GameCube Switch 2 outputs and filters them using
the input block's version marker. Switch motion-flick outputs require the
IMU block's matching version marker. Both digital and analog source editors
show unsupported stored codes as unavailable and reject selecting them on
older firmware. Core version-boundary tests cover the two markers. Physical
GUI write and power-cycle qualification remain open; installed firmware and
settings were not changed.

**Mac mapper fitted-output gate (2026-12-29):** The USB picker now offers only
fitted SInput destinations and the matching Wii Nunchuk or Classic extension
family for each mode. A previously stored output from another Wii family
remains visible. Both button and analog destinations are validated by the
same fitted lists used by the UI. Focused tests cover rejection and legacy
readback. This does not qualify a physical mapping save.

**Mac USB saved-console diagnostics and selection (2026-12-29):** The native USB page now
reads optional B1 saved-host metadata twice and shows console type, wake
policy, profile and priority without exposing addresses or keys. It can also
change only the next-connection preference through an exact B2 USB gate,
rechecking the firmware, settings and host list before the write and requiring
the durable ACK and two subsequent host readbacks. The same
strict reader used by authenticated configuration rejects a host list that
changes during the read. The installed diagnostic lacks B1, so physical GUI
qualification awaits a compatible firmware. See
[USB host-read qualification](qualification/mac-usb-host-read.md).

**Mac USB saved-profile interchange (2026-12-29):** The native USB page now has a
read-only route to the opt-in B6 durable profile snapshots. It requires the
current nine-block settings backup, reads all four records twice, checks each
record checksum, rechecks the settings snapshot after transfer, and exports a
device- and firmware-bound private `.hjpf` archive. A separate exact B7 gate
can restore one inactive slot from a same-device archive after both private
backups are exported, with fresh preflight and durable readback. An uncertain
commit stops without retry. The installed diagnostic does not expose B6/B7,
so this is source/simulation qualified only. See
[USB profile export qualification](qualification/mac-usb-profile-export.md).
No controller state was changed.

**Opt-in startup profile shortcuts (2026-12-29):** The Mac Profiles page can
read, edit and verify Capture + one D-pad direction shortcuts for the four
fixed saved profiles on firmware explicitly built with
`GCU_STARTUP_PROFILES=ON`. The extension is disabled by default and absent
from the installed controller. The existing global record's reserved bytes
carry an opt-in marker and four two-bit targets; old records have no active
shortcut. Recovery L/R + Plus, Plus pairing and ordinary A startup retain
precedence. A chord changes the current boot's live profile without
silently changing the durable manual default. The authenticated BLE command
uses compare-and-set, task-owned flash write and a durable acknowledgement;
the app then requires two matching readbacks and exported, device-bound
settings and shortcut backups. A same-device, same-firmware `.gcsc` shortcut
backup can be imported to populate the edit controls.
Production-handler virtual flash tests cover restart, stale edits and a
failed sector write. Physical chord, HHL coexistence, battery wake timing and
GUI read/edit/save/restart remain open. See
[startup shortcut qualification](qualification/startup-profile-chords.md).

**Mac controller tester continuation (2026-12-29):** The native USB tester now
offers a user-stoppable, two-minute read-only session in both the controller
view and USB diagnostics. It alternates raw/stick reports more frequently,
clears stale highlights after stopping, and shares the guarded production
transport with the stateful monitor test. This is source/simulation evidence;
live GUI input motion and physical report timing remain unqualified. The
installed controller and its settings were not changed.

**Mac saved-profile interchange continuation (2026-12-29):** The existing
private saved-profile import can now choose an archived source slot and an
inactive destination slot on the same controller and firmware pair. A
cross-slot import retains the destination name; a same-slot restore retains
the original full-record behavior. The guarded B7 restore still requires the
fresh current archive and two record readbacks. This is source/simulation
qualified only because installed firmware lacks B6/B7. Cross-device profile
migration remains open; no controller write ran.

**Opt-in turbo toggle continuation (2026-12-29):** Profiles 2–4 can select
bounded hold or press-to-toggle repeat for mapped face outputs. Profile 1
remains automation-free. A second press, disconnect, profile switch, time
reversal, settings generation change or 30-second run cap cancels a latch.
Hold-only records retain schema v1; a toggle setting uses schema v2, which
earlier firmware rejects without executing automation. The Mac editor offers
toggle only after an exact optional B3 capability reply. The guarded backup
format and source restore helper accept the toggle bit. Production C runtime,
virtual WebUSB/flash, sanitizer and Swift codec tests and an opt-in target
build pass. Physical behavior, old-firmware downgrade with a v2 optional
record, app pairing/read/write and full owner-kit restoration require further
qualification. The isolated `GCU_TURBO=ON` RP2040 build with pinned timestamp
`1798534804` produced UF2 SHA-256
`0f5176b32bcad913c7318b01d097000d901e6a073a395476d0dc83982d1de92b`;
linked FLASH is 438,268 B / 956 KiB and RAM 131,324 B / 256 KiB. This is an
offline test image, not a deployment package. Installed firmware/settings
were unchanged.

**Current firmware execution plan:** [firmware-completion-roadmap.md](firmware-completion-roadmap.md)
replaces the ten-chunk scheduling below for the firmware-only Goal. This file
retains historical source, test and physical evidence. Native iPhone app work
is preserved but deferred outside the current release.

**GCU-04/E06 private-state comparison:** The owner-package read-only launcher can
compare two private 64 KiB top-area captures without printing pairing data.
It detects changes to prior active record payloads and to the four reserved
settings/Bluetooth sectors; new optional records are allowed. Nine synthetic
tests pass. Actual post-install captures and restoration remain physical
gates, and `hosts-v1` installation is still blocked. See
[restoration limits](enhancement/private-top-restoration.md).
The exact 42-file owner-local package's checksum-verified comparison launcher
returned success for identical synthetic 64 KiB captures and a failing exit
status for a changed reserved sector. The eight package tests also pass.

**GCU-04/E06 closed-case radio maintenance:** The packaged ESP32 helper now
recognizes the protected RP2040 `1798360006` and uses the verified private
snapshot from immediately before its installation for any consented radio
restore. Five focused tests and the exact package's plan-only launcher pass;
the nine-block owner snapshot passes integrity verification. A live `0006`
CH340/ROM probe and restoration remain physical gates. No controller write ran.
See [backlog](enhancement/backlog.md) and [owner procedure](qualification/closed-case-owner.md).
The production settings command's live-wired, stale-session and dongle gates
also pass a sanitizer-backed virtual-controller check; the USB mux and ROM
transition still need physical evidence.

**GCU-09/E10 repeated Switch 1 wake policy:** The isolated controller-only
session can rearm after a clean bridge handoff only when gameplay has released
the radio. Two modeled cycles pass ASan/UBSan; a failed handoff cannot rearm.
The ESP32 link check retains the rearm symbol and reports 445,616 app bytes.
Raw RF, HLINK integration and physical timing remain unimplemented; see
[research](enhancement/switch1-controller-only.md). No device write ran.

**GCU-03/E04 joined Auto routing:** A sanitizer-backed fixture now runs
production HHL Auto planning with the production HAL host-page sweep and
completion callbacks in one process. It checks fallback only after both
Switch pages fail, sole-secondary success, and stuck teardown. The existing
separate HAL suite passes. Radio, timers and flash remain modeled; physical
multi-console behavior is unverified. See [host selection](enhancement/host-selection.md).
No controller write ran; E14 remains off.

**GCU-08 native notch tuning continuation:** The existing private-backup-
guarded app editor now offers one enabled notch's output angle and distance
alongside snap width. It preserves physical calibration and byte-identical
unchanged values, and rejects map reordering. Three focused tests, 127 Swift
Core tests (one owner-package skip), two Apple tests and both release app
bundles pass. Actual BLE/stick behavior remains a physical gate; see
[qualification](qualification/native-notch-snap.md). No device write ran;
E14 Change Grip/Order stays default-off and uninstalled.

**GCU-07 manufacturer mapper app regression:** The pinned HHL browser app
passed 27 expanded virtual-controller operations with the real mapper linked,
including its Switch/GameCube default-reset commands and fresh readbacks.
The 27 checks also pass in a combined real-mapper/RGB/turbo/sequence virtual
build and with optional host-profile source added. A production C reset test
now dirties and rechecks all nine default mapping profiles.
The test now resolves generated enum name/value entries correctly, so its
left-trigger slot assertion runs instead of being skipped. Physical HHL
mapping remains open. See [qualification](qualification/mapper-default-output-types.md).
The installed controller and E14 Change Grip/Order flag were unchanged.

**GCU-07/GCU-08 secure native disconnect fence:** The isolated authenticated
probe now waits for the exact Core Bluetooth terminal callback after manual
stop, failure or success before another scan. The app preserves its result
and fails closed on a stalled cancellation. The Swift suite and both app
release builds pass; physical radio timing remains open. See
[qualification](qualification/native-bluetooth-disconnect-fence.md). No
controller update was performed; E14 Change Grip/Order remains OFF.

**GCU-07 manufacturer mapper default types:** A production virtual mapper
test revealed that the default helper indexed enum arrays as bytes. The
source-only correction preserves the wire and storage format and sets
joystick, D-pad and digital default modes correctly. The prior source failed
the fault test; the corrected source passes ASan/UBSan, virtual calibration,
WebUSB regression and a default target build. Physical HHL mapping remains
open. See [qualification](qualification/mapper-default-output-types.md).
E14 Change Grip/Order remains OFF and uninstalled.

**GCU-08 native Bluetooth disconnect fence:** The Mac/iPhone configuration
client now waits for Core Bluetooth's terminal callback after disconnect
before allowing another scan or connection. A missing callback leaves an
explicit restart-required state. The Swift suite and both release app builds
pass; live callback ordering remains unverified. The controller was not
modified. See [qualification](qualification/native-bluetooth-disconnect-fence.md).
E14 Change Grip/Order remains default-off pending the actual console event.

**GCU-08 native notch snap editor:** The Mac/iPhone apps now offer a guarded
one-notch snap-width edit through the existing manufacturer settings restore.
It changes only one float and refuses maps that either the installed or new
firmware sorter could reorder. Two focused tests, the 126-test Swift Core
suite, two Apple tests, C layout check and both app builds pass. Live BLE,
stick feel, HHL coexistence and reboot persistence remain physical gates; see
[qualification](qualification/native-notch-snap.md). A source-only integrated
power-on-wake/host/RGB/automation/secure build also linked with the grip
candidate off. No controller setting or firmware was changed.

**GCU-10 stick accuracy continuation:** The production enabled-slot sort now
uses physical input angle, matching the adjacent-wedge lookup. A crossed
output-notch fixture fails on the previous source and passes with the fix
under ASan/UBSan; C layout and default/secure target builds pass. This source
change is uninstalled and requires physical calibration and HHL angle-editor
regression before release; see [stick angle qualification](qualification/stick-angle-order.md).

**GCU-07 bulk-reply handoff continuation:** Direct and cross-core deferred
configuration replies now recheck their captured sink at the final call site.
Injected USB and BLE-like owner handoffs no longer submit stale replies in the
compiled production fixture; sanitizers, the 21-operation official HHL virtual
app and default/secure target builds pass. An already queued transport packet
remains outside this guarantee. The installed pair is unchanged; see
[source ownership](qualification/webusb-source-ownership.md).

**GCU-10/E14 owner acceptance:** Change Grip/Order must free the GCU's player
slot, fade its LEDs and shut down, while a later deliberate A + Power startup
still works. The actual menu disconnect signal remains uncaptured, so the
source candidate and diagnostic stay off. The owner deferred its installation;
see [E14 qualification](qualification/change-grip-order.md).

**GCU-07 final input send:** BLE and dongle live-input callbacks now check
their captured session before queueing, and BLE uses a captured link handle.
Compiled production fault fixtures, 21 official HHL virtual operations and
protected/secure target builds pass. Already-queued radio packets and live
transport coexistence remain outside offline proof. No image was installed;
see [source ownership](qualification/webusb-source-ownership.md).

**GCU-07 cached input readiness:** A transport or same-link stream restart
can no longer reuse readiness cached before the eight-millisecond input slot.
Two pre-fix fault cases, ASan/UBSan, ThreadSanitizer, 21 official HHL virtual
operations and two target variants qualify the source fix. It is uninstalled;
see [source ownership](qualification/webusb-source-ownership.md).

**GCU-07 live input handoff:** A source-level null callback and stale input
report risk during transport handoff is corrected by capturing the sink
session. The pre-fix deterministic test fails; ASan/UBSan, ThreadSanitizer
and protected/secure target builds pass. This is uninstalled and does not
qualify physical Apple/HHL coexistence. See [source ownership](qualification/webusb-source-ownership.md).

**GCU-09 static controller boundary:** The pinned ESP32 controller archive's
CSB indication reader now has a checked input-offset fingerprint. Seven
focused tests pass. This does not supply the raw RF descriptor or timing
backend and does not change the installed firmware; see
[ROM boundary](enhancement/switch1-rom-boundary.md).

**GCU-04/E06 installer continuation:** A future pair transition now checks
optional settings supported by both source and target once more after the
target boots. A simulated postwrite change stops the transition at the
configuration stage. All 109 release-preflight tests pass (one owner-local
package test skipped); this does not open the private host-record restoration
gate or change installed firmware. See [installer qualification](enhancement/release-preflight.md).

**GCU-09 controller-hook diagnostic:** The isolated, uninstalled ESP32 probe
now checks two initialized ACL handoff function-table entries against offsets
independently verified in the pinned controller archive. Exact-source host
ASan/UBSan cases and an ESP32 target build pass; the final image and receipt
remain owner-local outside the release package. The bridge still lacks raw
Switch 1 RF transmit, receive timestamp and safe gameplay handoff. See
[ROM boundary](enhancement/switch1-rom-boundary.md). No installed firmware
changed.

**GCU-06/GCU-10 optional-record preservation:** The GCU record-pool scan now
reserves IDs 0–10 across optional-feature builds so a later flag-off build
cannot reuse a saved turbo or face-sequence sector during a settings write.
The production-HAL virtual flash regression and target-build evidence are
in [record-schema qualification](qualification/record-schema.md). This source
fix remains uninstalled and requires normal backup and physical validation
before deployment.

**GCU-04/E06 damaged-host guard:** The source-only installer now refuses a
private top-flash transition if an ID 5 field or host payload signature
survives a damaged record header. The former exact-header guard missed both
cases. The 103-test preflight suite passes with one optional package skip;
the physical host-record restoration gate remains closed. See
[release preflight](enhancement/release-preflight.md).

**GCU-04/E06 optional-record rollback guard:** A future target pair may
declare the RP2040 record ID count. Planner and runner reject a target too
small for declared source records, and the private ROM backup scan also
catches latent ID 9/10 sectors absent from the source manifest. The 108-test
preflight suite passes with one optional package skip. No image was flashed;
see [release preflight](enhancement/release-preflight.md).

**GCU-10/E14 uninstalled disconnect candidate continuation:** The optional
shutdown rule now covers an explicit host HID virtual-cable-unplug ahead of
FLOSS's local ACL close. Nine pinned FLOSS simulator cases and 27 option-on /
18 flag-off compiled RP2040 callback cases pass. The real Switch 2 menu event
has not been captured, so this rule remains off and physically unqualified.
The separate no-wake candidate now runs the same GAP session-close fallback;
its 24 compiled callback cases pass after a missed-HID-callback defect was
corrected. The installed firmware was not touched.
See [E14 qualification](qualification/change-grip-order.md).

**GCU-10/E14 visual diagnostic:** A separate source-only LED code can show
the strongest disconnect event during a menu trial while the controller
remains powered. It does not change ordinary shutdown or the default-off
grip fix. The actual menu signal and physical LED visibility remain open;
see [E14 qualification](qualification/change-grip-order.md).

**GCU-03/E04 optional Auto-slot continuation:** The source-only HAL now
includes secondary Switch hosts in the manufacturer Auto-mode Switch turn,
including when the legacy HHL pair is absent, and advances to the next mode
after bounded failure. Source-extracted ASan/UBSan routing, pinned FLOSS
callback/simulator, default, combined optional and manual-only target builds
pass; two combined UF2 images at `1798360009` match at SHA-256
`4a930345196a60d2e39fd6c0388b7740317af20e9c045805237cf628d3d48774`.
Physical multi-console Auto handoff remains open. The installed firmware was
not changed. See [host selection](enhancement/host-selection.md).
The follow-up source-extracted HHL Auto/HAL integration test passes under
ASan/UBSan across secondary-only, manual, disabled-mode and Wii/Steam fallback
cases; the pre-fix HAL fails its secondary-only assertion. No firmware build
was repeated for this test-only increment.

This is the authoritative execution ledger for the enhancement Goal. The owner has now authorized continuous offline work through the remaining backlog, superseding the earlier one-chunk pause rule. Stable IDs are `GCU-01` through `GCU-10`; do not renumber them. An individual chunk is not completion of the Goal. The installed RP2040 `1798360006` and ESP32 `0xB005` pair remains protected. Persistent firmware writes always require separate owner authorization.

## Current-state inventory

The GCU-07 manufacturer SAVE_ALL path now carries the original WebUSB session
through profile save and its delayed reply. A stale same-port virtual request
causes zero writes; fresh save, official HHL virtual operations and target
builds pass. See [SAVE_ALL qualification](qualification/webusb-save-admission.md).
Other manufacturer write/callback ownership and live transport behavior stay
open; the installed controller is unchanged.

GCU-07 source qualification now carries the original transport session from
WebUSB admission into the profile and default-off optional command handlers.
The forced-handoff negative control and production handler tests pass; see
[command admission qualification](qualification/webusb-command-admission.md).
Manufacturer write/callback admission and physical BLE coexistence remain
open. No enhancement image was installed.

The latest source-only GCU-07 continuation binds manufacturer configuration
and static-block reads, fingerprints and saved-profile snapshots to their
requesting WebUSB session. The forced-handoff fixture and actual official HHL
app virtual flow pass; see [read-session qualification](qualification/webusb-read-session.md).
The installed pair and GCU-07 physical acceptance status are unchanged.

| Area | State at roadmap creation | Source of detail |
| --- | --- | --- |
| Switch 2 power-on wake, compatibility-mode gameplay, battery indication | Working on installed pair; new optional source remains uninstalled | [baseline](enhancement/baseline.md), [wake refactor](enhancement/wake-refactor.md) |
| Pairing store, host capture/selection, profile handoff | Partly implemented behind opt-in flags; no complete physical multi-host proof | [host selection](enhancement/host-selection.md), [backlog E03–E04](enhancement/backlog.md) |
| Manufacturer HHL configuration | Existing production handlers retained; actual HHL app passed virtual-controller tests | [qualification matrix](enhancement/qualification-matrix.md) |
| RGB rules; turbo and face sequences | Partly implemented and offline tested, disabled by default | [RGB](enhancement/rgb-rules.md), [automation](enhancement/turbo.md) |
| Unified installer, recovery and optional-record backup | Offline planner and owner kit exist; `hosts-v1` install gate intentionally closed | [release preflight](enhancement/release-preflight.md) |
| Bluetooth configuration; native Mac and iPhone apps | Shared library and apps build; authenticated BLE transport and live app qualification remain | [native configuration](enhancement/native-config.md), [BLE security](enhancement/ble-config-security.md) |
| Switch 1 wake | Isolated protocol/radio experiments only; no integrated RF wake backend | [Switch 1 research](enhancement/switch1-wake-research.md) |
| Performance, power, full compatibility | Partial deterministic/virtual evidence; physical latency, current, modes and long-run stability remain | [qualification matrix](enhancement/qualification-matrix.md) |

The historical [enhancement roadmap](enhancement/ROADMAP.md), [backlog](enhancement/backlog.md) and [qualification matrix](enhancement/qualification-matrix.md) remain evidence, not competing task queues. Prefer existing implementations and qualified tests. Do not infer physical success from a build or emulator.

## Rules for every chunk

1. Start on the sole personal-fork branch `gcu-v1-enhancements` in both device and library repositories. Read this ledger and only the evidence affected by the chunk. Do not re-run unchanged, previously passing campaigns.
2. Keep experiments off the protected installed path. Isolate incomplete work behind existing flags or in a verified recoverable bundle. Do not create an unqualified deployment image.
3. Run the chunk's affected tests and integration build; investigate failures. Record actual target execution, production-handler emulation, protocol simulation and physical evidence separately. When configuration behavior changes, run the actual HHL app against the production-handler virtual controller.
4. Commit the library first if changed, update the device submodule pin, commit device source/tests/docs, and push only to each personal `origin`. Never push to manufacturer `upstream`, publish pairing/calibration/credential data, or flash without owner consent.
5. End with one local and one remote canonical branch per personal repo; archive unique abandoned branches before pruning. Verify clean worktrees, exact local/remote commit equality, submodule pin, private-artifact ignore, and independent recovery integrity. Use `python3 scripts/gcu-checkpoint.py --full` after pushing.
6. Change the ledger entry to `Completed` only after the acceptance criteria and remote gate pass. If physical evidence is indispensable, record `Blocked`, the exact missing experiment and completed offline work; continue with independent offline work in the next chunk under the owner's current authorization.

## Chunk ledger

Status values are **Not started**, **In progress**, **Blocked**, **Completed**. Effort is active engineering time, excluding waiting for owner participation and defect-driven surprises. The percentage at the bottom weights the remaining-work midpoint estimates; it does not recalculate past completed firmware work.

| ID | Status | Completed deliverables and tests | Commits / remote sync | Physical work and deviations |
| --- | --- | --- | --- | --- |
| GCU-01 | Completed | Authoritative ten-chunk roadmap and read-only two-fork checkpoint gate. Seven real-Git fixtures passed, including clean acceptance and dirty/unpushed/extra-branch/wrong-default/tracked-private rejection; Python compile and `git diff --check` passed. Full gate verified both private bundles and 2,480 recovery-kit files. | Device implementation `660deee4cb8e2b2846c79c45963aba2f058cabdc`; library unchanged `26992edc5e3ca0898017fba7da9ec44fce32dbea`. Canonical origins synchronized; closure is the device branch tip. | No physical validation applies. No firmware or app code changed; previously passing target, Swift and HHL suites were not repeated. |
| GCU-02 | Completed | Opt-in pinned FLOSS patch reports failed Classic saves and quarantines stale keys. The production HAL's guarded callback now refuses to overwrite any HHL Classic host address without a durable bond; the pre-fix callback fails the new test. Disposable patch replay passed 11 FLOSS suites, five host-sweep cases and five tests compiling the complete production GAP/HID connection callback bodies against FLOSS virtual flash, including restart, changed key, and inbound secondary peer during an outbound attempt. Production virtual-flash token/rollback passed. Two integrated opt-in builds match at UF2 SHA-256 `e06fbf4b023b4fc791f2f87aaddadea0b6b51671b4ee7552077bba04e2b99c40`; patch-off combined build passed. See [patch qualification](../patches/floss/README.md). | Device implementation `cdea176`, `a09be9e644d4fc954167c96b3299fdbfe3fb96f6`; library `935ed018512cc4bbb011d7f71ddef175cadb48f1`. Canonical origins synchronized after closure gate; closure is the device branch tip. | Host tests compile the production callback bodies with app/Pico shims, not the entire HAL scheduler or target binary. Real bond persistence, reboot, flash power loss and ESP32 radio behavior remain physical. The patch is opt-in and uninstalled; HHL app protocol code was unchanged, so its previously passing virtual app suite was not repeated. LE SMP cache and failed Classic deletion are outside this Classic-save increment. |
| GCU-03 | Completed | Existing versioned ID 5 host database, guarded owner controls, exact-bond profile task, and manual/automatic routing were retained. Fixed a lone-secondary automatic route that was skipped without an HHL pair and made a terminal profile handoff shut down before a stale report. Source-extracted production HAL routing/report tests passed under ASan/UBSan; pre-fix functions failed both new negative controls. Patched FLOSS production-callback tests passed 5/5, including exact secondary profile and changed-key rejection. Production virtual host control/capture with power cuts and reboot passed; profile task passed 15/15 under ASan/UBSan and ThreadSanitizer; console host/control CTest passed 2/2 under ASan/UBSan. The pinned official HHL app passed 21 production-virtual operations. Two integrated opt-in target builds match at UF2 SHA-256 `1fedd4d9efd8f696728c3ffecb0b017d3b13bc2b431db2c3634332c74fe233e7`; flag-off target built. See [host selection](enhancement/host-selection.md). | Device implementation `470117770f23f77af2ea11c92212e783f94c7d9d`; library `c0b6126f7d7c0b13ece9dfd54788c07a98d5d313`. Canonical origins synchronized after closure gate; closure is the device branch tip. | Full target HAL scheduling and ESP32 RF were not emulated. Physical two-console enrollment, manual/automatic page timing, power-cycle persistence, first-report timing, wake selection, HHL compatibility, and failure-shutdown behavior still require controlled validation after GCU-04 recovery preparation and separate flash authorization. The installed pair remains `1798120004 / 0xB005`; no flash occurred. Existing configuration handlers and apps were reused, not reimplemented. |
| GCU-04 | Completed | Reused checked double-read nine-block and private 64 KiB BOOTSEL backups, bounded sector restore and pinned ROM adapters. Corrected partial ESP32/RP2040 write failure guidance, rejected invalid target optional-record plans and loose private-backup permissions before USB/write consent. Added a checked owner-local `RecoveryPlan.command` with source-pair rollback map; automatic resume/rollback remains disabled. Focused installer suite 83/83, recovery suite 20/20 under bundled runtime, Swift 55 tests with one optional owner-package skip, then exact-package app selection 5/5. The exact 33-file package passed checksums, clean-environment plan/map launch, packaged-code fake-flash recovery chain and tamper rejection. See [GCU-04 report](qualification/gcu-04-recovery.md). | Device source `f489a8b`; library unchanged `c0b6126f7d7c0b13ece9dfd54788c07a98d5d313`. Canonical origin synchronization and closure gate verified after final ledger commit. | The protected installed pair was untouched. `hosts-v1` transitions remain deliberately blocked: no physical private top-area ROM restore, OS-level USB exclusivity or post-restore pairing/calibration proof. Owner-assisted non-writing ROM preflight and separate flash authorization are required before any future installation. This chunk closes the offline package increment, not physical recovery qualification. |
| GCU-05 | Blocked | Fixed the off-by-default powered-standby HOME path using a fresh voltage sample before radio wake; old source failed the new negative control. Production standby hook passed ASan/UBSan with and without manual host routing, including low/failed sample, five-minute refresh, charger arrival and manual Power. PMIC/shutdown, battery CTest 2/2, HLINK/HCI wake and protected power-on tests passed. Two integrated opt-in target builds matched at UF2 SHA-256 `32d924d8bfc4c8cc4491a1de19e4751454483cdc265d7f25c00f6302e41a3c38` (460,924 B FLASH, 133,820 B RAM). The native-standby single-host target ran 16 compiled reconnect callback cases; the official HHL app passed 21 production-handler virtual checks. See [GCU-05 report](qualification/gcu-05-power.md). | Device implementation and ledger committed/pushed on the canonical branch; library unchanged `c0b6126f7d7c0b13ece9dfd54788c07a98d5d313`. Exact hashes and remote sync verified at the closure gate. | No new image was flashed. Controlled Switch 2 wake/reconnect, actual standby current, charge/voltage and HHL checks on a new candidate require a reviewed package, non-writing recovery preflight and separate deployment authorization. `hosts-v1` installation remains gated by GCU-04 physical recovery qualification. Do not label this optional standby behavior physically accepted; GCU-06 was later advanced for source-only work by explicit owner request. |
| GCU-06 | Completed | Reused opt-in RGB, profile, turbo and face-sequence implementations. Fixed older firmware overwriting an unsupported future turbo record; the new test failed on old source. ASan/UBSan and ThreadSanitizer each passed 7/7 C engine/runtime cases; 8 production report serializers, 4 virtual persistence tests, 21 official HHL browser operations, 55 Swift tests (one owner-package skip), Mac and unsigned iPhone release builds passed. Two combined target builds matched at UF2 SHA-256 `135920215054dc9c507cc4fabb25eae14f833fe783d0d16212c26afd5783d290`. See [GCU-06 report](qualification/gcu-06-rgb-automation.md). | Library `f4ca93187049f2d979c894facd89039710e29a45`; device source, tests and ledger committed/pushed on canonical branch after qualification. | Explicit owner request advanced source-only GCU-06 despite GCU-05 physical gate. No image was installed. Live LED/current/input timing, optional-record recovery, configuration editing and Switch 2 regression remain physical deployment gates. |
| GCU-07 | In progress | The default-off authenticated GATT service has a durable level-4 bond gate, nonce, sequenced PING/ACK, cached power STATUS and indexed read-only manufacturer blocks. A restricted, guarded B2/B3/B4/B5 settings route binds queued dispatch and delayed replies to one authenticated session, fences a missing-reply timeout, and avoids live input streaming. The Apple debug probe has guarded optional edits and host selection; it compares two complete RGB, turbo and face-sequence snapshots and offers checked local exports. The normal scanner is disabled during a secure diagnostic. An atomic generation claim closes the sink check-then-set race; legacy BLE/dongle stops and final bulk replies now check captured sessions. Production callback ASan/UBSan, 50,000 malformed frames, source WebUSB ASan/UBSan and ThreadSanitizer including 400 concurrent races, extracted dongle handoff fault test, four pinned FLOSS simulator cases, eleven patched FLOSS suites, 84 Swift Core tests (one owner-local skip), two Apple tests, Mac/iPhone app builds, 21 official HHL virtual operations and ordinary/opt-in RP2040 target builds pass. See [patch qualification](../patches/floss/README.md), [service candidate](enhancement/secure-ble-service.md), [face readback](qualification/secure-face-read.md) and [atomic claim](qualification/webusb-atomic-claim.md). | Library `1e2ef49`; matching device source, tests and submodule pin on the personal canonical branch. No image installed. | Guarded B2/B3/B4/B5 writes remain opt-in. A packet accepted by the radio queue cannot be revoked; live Mac/iPhone pairing, file export, HHL and Switch coexistence still require qualification. |
| GCU-08 | In progress | Shared guarded editors, private backups and Mac read-only installer plan predate this chunk. The isolated secure probe and main configuration client ignore stale CoreBluetooth callbacks; the main client has a 20-second setup deadline and eight-write queue bound. The debug probe can twice read all nine manufacturer blocks, optional RGB/turbo/face records and the complete host list; it has guarded optional edits, including host selection, but is not a normal settings workflow. The ordinary native view now edits four manufacturer joystick deadzones through the existing backed-up settings restore. The Apple retry decision passed a bounded/error-class unit test; 86 core Swift tests (one owner-local skip), two Apple tests and both release app builds pass. | The debug host selector is published at device `7318c27`; later source/docs updates are on the canonical branch. No app or enhancement firmware was installed. | Live iPhone/Mac pairing, signed iPhone installation, manufacturer settings round trips and Mac installer UI need physical qualification; this chunk is not accepted. |
| GCU-09 | In progress | Reused the isolated Classic HCI feature/parser probe. Its SRAM-only launcher now admits the exact installed `1798360006 / 0xB005` pair; focused gate, ASan/UBSan parser and target build passed. Current image SHA-256 and SRAM span are in [Switch 1 research](enhancement/switch1-wake-research.md). | Source and ledger committed/pushed in device `0c16080`; no ESP32 source changed. | Diagnostic was not loaded on the controller. Standard HCI capabilities, exact ROM/shared-memory hooks, RF timing, Switch 1 wake and gameplay handoff require physical evidence or an isolated ESP32 backend. No new image installed. |
| GCU-10 | In progress | Production report-mode tests cover Switch buttons/stick bounds, Wii motion/IR and N64 axis limits; a signed Switch stick clamp defect was corrected. The enabled stick-notch sort now uses physical input angle; the prior source fails a crossed-notch test and the corrected source passes sanitizers and target builds. E14 Change Grip/Order has a default-off source candidate and trace, but no physical menu-event capture. | See the E14, Switch input and stick-angle qualification entries. No new firmware installed. | Integrated release, full manufacturer/platform regression, physical stick calibration and latency/current, E14 menu capture and separately authorized installation/acceptance remain open. |

**GCU-07 ATT transport continuation (device `e9f2465` onward):** A size-equivalent
54-byte face-sequence command traverses pinned FLOSS HCI/L2CAP/ATT/GATT at
negotiated MTU 57 and 185. An opt-in patch rejects an oversized write at MTU
56 and an oversized client notification; both negative controls fail on the
original stack, while four patched
transport tests, 11 FLOSS suites, the production secure callback sanitizer
test and a combined source-only RP2040 build pass. Physical Apple/ESP32 MTU
negotiation remains unverified. See [ATT qualification](qualification/floss-att-mtu.md).

**GCU-04 recovery identity continuation:** The separately gated BOOTSEL
backend has a pinned picotool flash-ID probe with same-ROM-address checks.
An optional private binder now verifies a 64 KiB backup against three live top-area
reads surrounding that RAM-only ID probe and stores an owner-only, checksummed
flash-ID receipt. The experimental restore rejects a mismatched receipt before
sector writes and rechecks the ID before consent. Ninety-eight release-preflight
tests pass. The receipt is not a signature and the picotool RAM helper has not
been physically qualified on the GCU. Older backups remain on the manual path;
the `hosts-v1` installation gate remains closed. See [restore guide](enhancement/private-top-restoration.md).

**GCU-07 transport prerequisite (library `204aba2`):** Production WebUSB dispatch now
checks which transport owns the reply sink before processing queued USB, BLE
or dongle commands. The compiled WebUSB handler test and default-off and
opt-in RP2040 target builds pass. This guards command admission, while
session-bound asynchronous replies and an exclusive sink claim remain open;
secure writes remain disabled. See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 guarded release continuation (library `1ef2d7d`):** BLE disconnect and dongle stop now
release the WebUSB reply sink only while they still own it. The production
WebUSB sanitizer fixture covers a stale release after transport handoff;
default and experimental target builds pass. A stale saved predecessor sink,
cross-core ownership and delayed reply binding remain open. This is source
qualification only; installed firmware is unchanged. See [source ownership
qualification](qualification/webusb-source-ownership.md).

The older detached GCU-05 hotfix worktree at
`GCU-R4K-Local/GCU-05-Hotfix-Source` held five uncommitted diagnostic/wake
edits and duplicated the canonical checkouts. Before removing that worktree,
its complete file tree was archived locally at
`.git/archives/gcu05-55d43ba/source-with-uncommitted.tar.gz` (SHA-256
`8b36eb8c11e02f33dc538f1f23a17781d48d008461342cdb3d5825e1c6f9fbc6`),
extracted and byte-compared to the original. Verified full-history device
and library Git bundles are in that directory. This archive is owner-local
and untracked. The single-worktree checkpoint gate now passes; no unique
hotfix edits were merged into the protected wake baseline.

**GCU-07 reconnect-bound reply continuation (library `0d553f2`):** A WebUSB session generation
now distinguishes repeated claims by the same BLE, dongle or USB sink. The
RGB rule queue drops work accepted by a previous session and replies through
that captured session; deferred replies carry the generation. Compiled
production WebUSB and RGB handler tests pass under sanitizers, with default
and opt-in target builds. Remaining optional handlers, manufacturer callbacks,
cross-core queue synchronization and write ownership still block secure
wireless settings writes. See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 automation reply continuation:** The optional turbo and face-sequence
queues now reject work from a prior same-transport session before saving and
bind immediate and delayed replies to the captured session. Six sanitizer
targets, a combined RP2040 build and 21 official-HHL browser/virtual checks
pass. Source-only work remains in progress; no new firmware was installed.
See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 host-control reply continuation (library `792a753`):** Optional host selection, owner
classification, wake preference and priority writes now reject queued work
from a prior session. A 20,000-request production-handler concurrency test,
ASan/UBSan host-record checks, combined target build and 21 official-HHL
virtual checks pass. This does not enable sensitive wireless writes or change
the installed controller. See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 private restore continuation:** Opt-in inactive-profile restore now
keeps one session generation across staging, commit, task write and reply.
Seven production-handler virtual-flash tests include a same-USB-sink
reconnect after COMMIT with no write or stale reply. The combined target and
21 official-HHL virtual checks pass. Exclusive write ownership and other
manufacturer confirmations remain open; this was not installed. See [source
ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 manufacturer save continuation (library `6ec3a5b`):** The ordinary SAVE_ALL confirmation
now keeps the WebUSB session that requested the save. A reconnect does not
receive an old acknowledgement; a fresh save still completes. Five
manufacturer-restore virtual tests, seven private-profile restore tests,
the compiled WebUSB sanitizer fixture, both target builds and 21 official-HHL
browser checks pass. The source remains uninstalled, and this does not cancel
an in-progress flash write. See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 deferred reply continuation (library `058bf62`):** The WebUSB cross-core deferred ring
now has a bounded atomic lock and session-tagged entries. A 2,000-reply
ThreadSanitizer stress case, ASan/UBSan, default and combined RP2040 builds,
and 21 official-HHL virtual checks pass. Transport sends can still overlap a
handoff, and BLE can retain an obsolete predecessor sink; secure writes stay
disabled and no image was installed. See [source ownership
qualification](qualification/webusb-source-ownership.md).

**GCU-07 BLE predecessor continuation (library `5a8f40e`):** A dongle stop now invalidates its
sink if a BLE configuration session had temporarily displaced it. A compiled
production BLE callback fixture passed three ownership transitions under
ASan/UBSan; default and combined RP2040 target builds pass. The installed
pair is unchanged. Concurrent send/handoff and authenticated wireless
writes remain open. See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 queued-command continuation (library `0837262`):** Legacy BLE and dongle
receive queues now retain the WebUSB session generation at arrival, rejecting
commands and unread markers from an older link after a same-sink reconnect.
Production WebUSB, BLE callback and source-extracted dongle callback tests pass
under ASan/UBSan; WebUSB also passes ThreadSanitizer. Default and combined
opt-in RP2040 builds and the pinned official HHL virtual app's 21 operations
pass. These are source-only checks. Exclusive reply ownership and live radio
behavior remain open; secure wireless writes stay disabled. See [source
ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 profile reply continuation (library `a4055ba`):** A delayed manufacturer
profile acknowledgement now retains the requesting WebUSB session. A
production-handler/virtual-flash reconnect test, 15 profile handoff tests,
default and combined target builds, and the official HHL app's 21 virtual
operations pass. The installed firmware remains unchanged. An in-progress
profile save still completes after disconnect; live HHL/transport behavior
and other manufacturer reply paths remain open. See [source ownership
qualification](qualification/webusb-source-ownership.md).

**GCU-07 asynchronous confirmation continuation (library `f046843`):** The
manufacturer IMU calibration and haptic test now tie their delayed replies
to the link that started them. Production IMU/WebUSB virtual and extracted
haptic callbacks pass ASan/UBSan reconnect cases; both target builds and 21
official-HHL virtual checks pass. No image was installed. Immediate replies,
send/handoff overlap and physical BLE/HHL coexistence remain open. See
[source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 restricted write continuation:** The first authenticated wireless
settings route is source-qualified for optional turbo, RGB and face-sequence
commands. Queued task dispatch, response fragmentation, timeout fencing and
same-sink stale release passed the compiled production callback tests; a
settings-only sink prevents ordinary input streaming. Ordinary and combined
RP2040 builds, the affected Swift tests, source WebUSB sanitizers, Mac/iPhone
app builds and official HHL virtual checks pass. This remains an uninstalled,
default-off candidate. Concurrent sink claim/handoff and live Apple pairing
remain open; GCU-07 is not complete. See [service candidate](enhancement/secure-ble-service.md).

**GCU-07 captured-sink send continuation (library `0dfc459`):** Direct and
deferred replies now use their captured static transport sink rather than a
possibly newer global sink. A forced handoff test, ASan/UBSan and
ThreadSanitizer passed, as did default and combined target builds and 21
official HHL virtual operations. This prevents cross-transport redirection,
but is not an atomic ownership claim and cannot prove safety for a BLE sink
whose connection handle changes during an in-flight send. No new image was
installed. See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 secure-mode close continuation:** An exact sink release now clears
the WebUSB stream flag, while a stale close cannot stop a newer owner. The
production GATT fixture passes both cases under ASan/UBSan and the affected
combined target builds. This is uninstalled source; physical configuration
mode and real transport handoff remain open. See [source ownership
qualification](qualification/webusb-source-ownership.md).

**GCU-07 exact reply continuation:** The secure sink's optional session-aware
send callback rejects an old reply after same-sink BLE reconnect. A forced
handoff test, source sanitizers, both RP2040 target variants and 21 official
HHL virtual operations pass. Manufacturer sink callbacks retain their legacy
behavior. Atomic secure sink claim, native-app write flow and live radio
coexistence remain open. See [source ownership qualification](qualification/webusb-source-ownership.md).

**GCU-07 read-only identity continuation:** The optional authenticated service
now returns the RP2040 build and cached ESP32 version in an exact-session
reply. The debug Mac/iPhone probe parses and displays the pair without a
settings write. The production GATT ASan/UBSan fixture, 64 Swift Core tests
(one owner-local skip), Mac/iPhone builds, default and reproducible opt-in
target builds pass. This is uninstalled source. See [identity qualification](qualification/secure-ble-identity.md).

**GCU-07 read-only RGB continuation:** The debug secure-service probe can
inspect the full bounded RGB rule set and low-battery threshold twice with ordered, exact-session responses,
then export a checked `.gcrb` backup without a settings write. Pure Swift
reader tests, full app tests and native
builds pass; CoreBluetooth and radio coexistence remain physical gates. See
[RGB qualification](qualification/secure-rgb-read.md).

**GCU-07 read-only turbo continuation:** The debug secure-service probe can
read the four turbo profiles twice and export a checked firmware-pair-bound
`.gctb` backup. The secure codec and app tests pass; the installed controller
does not expose this service. See [turbo qualification](qualification/secure-turbo-read.md).

**GCU-07 read-only face-sequence continuation:** The debug secure probe now
reads four ordered face-sequence profiles twice and prepares a checked `.gcsq`
export only when both complete reads match the authenticated firmware pair.
The normal app scanner is disabled while this check is active. The Swift
suite passed 69 Core tests (one owner-local skip) and one Apple test; both
native release targets built. Device `bcea58d` and `a934b3d` are synchronized.
Live Apple pairing, file export and encrypted transport behavior still need
physical qualification after separate installation approval. See
[read-only qualification](qualification/secure-face-read.md).

**E12 Classic delete durability continuation:** An optional fourth pinned
FLOSS patch verifies Classic bond deletion, host forget and delete-all by
readback. Four new failure-injection cases fail against the prior Classic-save
patch and pass after this patch; all 11 nonperformance FLOSS suites pass.
Two source-only integrated builds match at UF2 SHA-256
`7e6af039aa3cbf3125120d285ecaa2482002a476a8f90ddf9bfbaea4b714556d`.
Device `4e15f54` is synchronized. The installed pair and pinned submodule are
unchanged; physical flash-loss and private recovery checks remain. See
[qualification](qualification/floss-classic-delete.md).

**E14 Change Grip/Order backlog:** The owner reports that the installed GCU
reconnects immediately when this Switch 2 menu disconnects controllers. The
desired behavior is LED fade followed by shutdown, while an intentional
startup must continue to reconnect. An earlier candidate passed 19 modeled
callback cases but missed a peer HID-channel close that ends in local ACL
reason `0x16`. The current default-off source candidate covers that modeled
channel-first path and passes 24 cases; the actual menu disconnect path has
not been captured. Keep the fix
uninstalled and collect physical HID-channel, control and GAP evidence
before qualifying it. See [E14 qualification](qualification/change-grip-order.md).

**GCU-07 legacy sink close continuation:** The ordinary BLE configuration
link and dongle now capture the sink session when they become owner, then
release only that session. An injected same-pointer new link survived the old
BLE close; production GATT and WebUSB sanitizer tests and two target variants
passed. Library `2946a57` is on the personal canonical branch. In-flight
send/handoff behavior still requires separate qualification. See
[transport qualification](qualification/webusb-atomic-claim.md).

**GCU-07 legacy reply send continuation:** Ordinary BLE and dongle bulk
replies now check the exact session at the final callback. The extracted
production dongle callback rejects a stale reply after a same-pointer claim
and a forced handoff during its poll wait; production BLE and WebUSB fixtures
pass sanitizer checks, and protected/combined target builds compile. Library
`3dceffe` is synchronized. Radio-queue acceptance and live cross-transport
handoff remain unverified. See [transport qualification](qualification/webusb-atomic-claim.md).

**GCU-07 private settings read continuation:** The debug Mac/iPhone probe can
optionally read all nine manufacturer blocks twice through the authenticated
service and offer a device-bound private `.hjb2` archive. The 240-slice Swift
codec and compiled production GATT callback fixtures, failure cases, full
Swift suite and both release app builds pass.
The installed controller remains unchanged; live secure pairing, export and
HHL coexistence still require physical qualification. See [read qualification](qualification/secure-settings-read.md).

**GCU-07 authenticated edit continuation:** The debug-only native view can
now prepare a one-shot turbo edit after exported private device-bound settings
and turbo backups match fresh twice-read snapshots. The service carries one
authenticated B3 SET result; the client requires its ACK and two target
readbacks, and treats a disrupted write as uncertain without retry. Three
focused Swift tests, the 76-test Core suite, one Apple test, production GATT
ASan/UBSan and Mac/iPhone app bundles pass. Live level-4 pairing, CoreBluetooth
ordering, durable settings and HHL coexistence remain physical gates; no
image was installed. See [edit qualification](qualification/secure-turbo-edit.md).

**GCU-07 secure ACK hardening:** The debug client now acknowledges the exact
latest request on its authenticated session for every secure operation,
including PING and STATUS. The shared codec rejects stale, malformed or
cross-session requests. Eleven focused codec cases, the 77-test Core suite
(one owner-local skip), one Apple test and both release app builds passed;
live BLE timing remains unverified. The protected installed pair is unchanged.

**E09 report freshness continuation:** The compiled production Bluetooth
report callback now has ASan/UBSan checks for delivered-only Wii timestamps,
pool-busy freshness, unsendable state and discarding a retry after failed host
handoff. `test-report-gate.sh` passes. Physical latency and packet-loss rates
remain unmeasured; no firmware source or installed image changed.

**GCU-07 face edit continuation:** The debug native view now connects its
device-bound backup gate to one authenticated B5 SET, result ACK and two full
four-profile readbacks. It rejects a changed unrelated profile and checks the
negotiated ATT write length before B5 or turbo B3 dispatch. The 78-test Core
suite (one owner-local skip), two Apple tests and production GATT B5 callback
fixture under ASan/UBSan pass. Live BLE ordering, actual settings durability,
HHL coexistence and physical radio behavior remain unqualified; the installed
pair is unchanged. See [face qualification](qualification/secure-face-read.md).

**GCU-04/GCU-08 recovery bookkeeping continuation:** Fresh private ROM
top-area captures now include a mode-0600 checksum sidecar. The guided
installer rechecks it before either processor consent, and the separate
restore entry can use it instead of a copied terminal hash. Eighty-five
release-preflight tests pass. This does not lift the `hosts-v1` gate or
qualify a physical ROM write. See [restore guide](enhancement/private-top-restoration.md).

**GCU-05 offline continuation (candidate prepared; status remains Blocked):**

An ignored owner-local, single-host powered-standby RP2040 candidate and a
33-file guided installer package are pinned to device source `b36d7fd` and
library `c0b6126`. Candidate and package hashes, packaged non-writing install
and interrupted-write recovery plans, and native macOS app plan selection
passed. See the [exact package receipt](qualification/gcu-05-power.md).
The controller was unavailable over USB, and the owner chose to continue
without it. Current installed-baseline reads, exact-package non-writing ROM
preflight, deployment authorization and physical wake/current/configuration
acceptance remained pending at that checkpoint. No flash occurred.

**GCU-05 live read-only continuation:** The Mac subsequently identified the
installed `1798120004 / 0xB005` pair, and two reads of nine configuration
blocks matched. A new ignored private snapshot matched the preceding private
backup 9/9 by block hash. A five-second WebUSB diagnostic captured 590 reports
without read timeout or disconnect. The exact package and 2,480-file recovery
kit passed integrity checks. Independent ROM entry/exit, powered-standby
current, new-image wake and reconnection still require physical qualification
and separate flash authorization. See the [GCU-05 receipt](qualification/gcu-05-power.md).

**GCU-05 intermittent installed wake (physical blocker):** In adjacent
controlled trials, a read-only USB/ROM reset was followed by a Mac-observed
native beacon, Switch 2 wake and automatic gameplay; after the next console
sleep and GCU shutdown, the same A-held startup produced no observed beacon,
no display wake and no gameplay reconnection. Before those trials, the Mac
verified RP2040 `1798120004`, ESP32 `0xB005`, a valid native record and nine
unchanged active settings blocks. There were no persistent writes between
trials.
A source-only candidate now guards a transient PMIC status read and late ESP32
bridge greeting; host safety tests, compiled-hook emulation and two matching
target builds passed. It remains uninstalled and is not a proven physical fix.
See the [regression investigation](qualification/gcu-05-intermittent-wake.md).
GCU-05 remains **Blocked**, and no new firmware was flashed. GCU-07 may begin
as a separately requested **offline, isolated source increment** because its
configuration-service schema depends on completed GCU-03, GCU-04 and GCU-06
source work. It must not modify the protected installed wake path or claim
deployment readiness while this regression and GCU-05 physical acceptance
remain unresolved.

**GCU-05 closed-case installation, failed wake acceptance:** The owner
subsequently authorized one RP2040 application write through the existing
HOJA USB updater with the case closed. The exact `1798360005` package preserved
the installed bootloader and private top area, verified the complete
application by readback, and returned in normal USB mode as `1798360005 /
0xB005` with all nine settings blocks unchanged. ESP32 was not written.
On multiple subsequent battery starts, the GCU connected for gameplay,
including when started before the console woke, but did not wake the sleeping
Switch 2. The prior yellow indication was absent; source inspection shows
white is requested during the wake exchange, so color alone does not identify
the failure stage. GCU-05 remains **Blocked** on a discriminating passive RF
capture, defect correction, repeated wake and automatic gameplay reconnection,
HHL app recognition, and physical power behavior. Do not treat the Mac readback
or improved gameplay connection as wake acceptance. See [the installation
receipt and failure record](qualification/closed-case-hotfix.md).

### GCU-01 — Repeatable checkpoint and continuity gate

**Objective and deliverable:** make the cleaned two-fork baseline and private recovery/branch archives verifiable by future sessions, with this stable ledger and a read-only checker. **Prerequisites:** prior reconciled `gcu-v1-enhancements` branches and intact owner kit. **Implementation:** inventory existing source/apps/evidence; write `scripts/gcu-checkpoint.py` to verify clean single branches, exact personal origins and remote tips/defaults, device-to-library gitlink, private ignore, archive hashes and kit manifest; add real-Git fault fixtures. Avoid firmware changes. **Tests:** fixtures must accept a clean synchronized pair and reject dirty, unpushed, extra-branch and tracked-private states; run the checker against both actual forks and exact owner kit after publication. Existing firmware/app/HHL results remain valid because target code is untouched. **Emulation/physical:** Git fixtures and kit integrity only; no physical testing. **Acceptance:** checker passes after push, fixture failures are detected, ledger records evidence and resume command. **Effort:** 0.5–1 day, low uncertainty. **Hygiene/publication:** apply all six rules above; device fork only unless a library defect is found. **Stopping point:** publish the ledger/checker, verify gate, pause before GCU-02.

### GCU-02 — Durable radio bonds and whole-HAL event contracts

**Objective and deliverable:** ensure Classic bond save failures, reboot persistence and inbound/outbound callback identity cannot falsely select a host. **Prerequisites:** GCU-01; pinned FLOSS and current host-store format. **Implementation:** replay the existing FLOSS durability patch, decide a maintained pin or fail-closed adapter, integrate only proven corrections, and exercise HAL callback ordering, store failure and restart. Do not change pairing identities. **Tests:** production-source flash fault injection, patched FLOSS suites, callback/state-machine regression, target build and unchanged Switch 2 wake tests. **Emulation/physical:** FLOSS simulation and virtual flash; real reboot and bond durability remain physical. **Acceptance:** a failed save is reported as failure, wrong-key/peer events cannot select a host, regression/build pass; physical gap is explicit. **Effort:** 2–5 days, medium uncertainty. **Hygiene/publication:** apply global rules; update library pin and device branch if either changes; archive any experimental FLOSS work before deletion. **Stopping point:** one qualified durable-bond source increment or a precise hardware-only blocker, then pause.

### GCU-03 — Multi-console selection and profile handoff

**Objective and deliverable:** complete the opt-in host database, exact-bond recognition, automatic/manual selection, and deterministic first-report profile handoff. **Prerequisites:** GCU-02 bond contract. **Implementation:** close whole-HAL and configuration-handler gaps; preserve unknown-type behavior and manufacturer HHL slot; finish migration/invalid-record handling. **Tests:** production-handler flash/power-cut cases, two-host event-order and profile stress, mode/reconnect regression, actual HHL app virtual flow, integrated build. **Emulation/physical:** protocol and HAL simulation; physical two-console pairing, persistence and timing still required. **Acceptance:** no guessed console type, no wrong-key selection or stale profile/report, no manufacturer regression. **Effort:** 3–7 days, medium/high uncertainty. **Hygiene/publication:** global rules, both forks if affected. **Stopping point:** source-complete opt-in feature with explicit physical gate; pause.

### GCU-04 — Recovery-aware unified installation

**Objective and deliverable:** make future-pair installation recoverable, including `hosts-v1` and every enabled optional record, without weakening independent ROM recovery. **Prerequisites:** GCU-03 stable storage schema and current owner kit. **Implementation:** finish private double-read backup and checked restore, compatibility manifest, interrupted-write resume, pair rollback and non-writing preflight; keep write gates closed until qualified. **Tests:** exact packaged plan, corruption and power-loss injection, recovery helper/ROM adapter simulation, Apple Silicon clean-offline run, hashes and app handoff. **Emulation/physical:** no virtual test proves physical ROM access; owner-assisted non-writing ROM checks are required before authorization. **Acceptance:** exact package recovers from modeled failures, private data stays local, and any unverified write path fails closed. **Effort:** 3–7 days plus physical session, high uncertainty. **Hygiene/publication:** global rules; never commit owner backups. **Stopping point:** install/recovery candidate and explicit physical preflight gate; pause.

### GCU-05 — Switch 2 wake, power and battery lifecycle

**Objective and deliverable:** preserve the installed Switch 2 wake path while qualifying optional standby, shutoff, reconnection, charging and battery safety as one lifecycle. **Prerequisites:** GCU-02–04 and controlled physical test authorization for any new image. **Implementation:** resolve reproduced timing/state defects only; keep battery-protection thresholds and manual ship mode unchanged. **Tests:** state-transition and unexpected-reset fault tests, charge/ADC boundaries, wake/reconnect protocol simulation, target build and HHL regression. **Emulation/physical:** screen wake, gameplay return, actual current and voltage require hardware. **Acceptance:** wake and reconnect pass controlled physical trials without battery/configuration regression, or mark exact physical blocker. **Effort:** 3–8 days plus physical session, high uncertainty. **Hygiene/publication:** global rules; no flash without separate consent. **Stopping point:** qualified lifecycle increment or documented physical blocker; pause.

### GCU-06 — RGB, profiles and optional input automation

**Objective and deliverable:** finish coherent guarded RGB status rules, profile behavior, remapping coexistence, turbo and face sequences while preserving default inputs. **Prerequisites:** GCU-03 profiles and GCU-05 power behavior. **Implementation:** close remaining report-format, UI setting and LED/power edge cases; keep an automation-free profile. **Tests:** production report serializers across supported modes, sanitizer/concurrency/flash tests, HHL virtual app, target and app builds. **Emulation/physical:** input timing, LED current/color and live mode behavior require hardware. **Acceptance:** optional settings persist, forbidden modes suppress automation, normal input and manufacturer status remain unchanged. **Effort:** 3–7 days, medium uncertainty. **Hygiene/publication:** global rules for each affected fork. **Stopping point:** offline-qualified opt-in feature set with physical limits listed; pause.

### GCU-07 — Authenticated Bluetooth configuration service

**Objective and deliverable:** a versioned, explicitly activated, encrypted owner-authenticated service for sensitive optional configuration. **Prerequisites:** GCU-03–06 schemas and protected gameplay behavior. **Implementation:** integrate the isolated passkey/security components into a separate BLE mode, reject replay/unauthorized writes, preserve HHL and Switch 2 paths; keep wireless firmware updates disabled unless recovery/security qualify. **Tests:** production GATT authorization faults, reconnect/replay/fuzz, HHL coexistence, Swift protocol tests and target build. **Emulation/physical:** Mac/iPhone BLE pairing and radio coexistence require hardware. **Acceptance:** no sensitive write over the legacy unencrypted token path; explicit activation and recovery work. **Effort:** 5–12 days, high uncertainty. **Hygiene/publication:** global rules; no tokens or secrets in Git. **Stopping point:** secure-service candidate or documented protocol/hardware blocker; pause.

### GCU-08 — Native Mac and iPhone configuration applications

**Objective and deliverable:** complete shared guarded editors, diagnostics, backups and independent Mac USB install/recovery access around the qualified firmware protocol. **Prerequisites:** GCU-07 transport and GCU-04 installer. **Implementation:** finish missing app workflows, signing/distribution preparation, readback and error recovery; reuse manufacturer commands and existing Swift library. **Tests:** Swift unit/integration/UI fixtures, signed/unsigned build checks, virtual production configuration, HHL compatibility. **Emulation/physical:** live BLE, calibration and macOS USB workflow require devices. **Acceptance:** safe configuration round trips with rollback/readback and no proprietary app dependency for ordinary HHL settings. **Effort:** 4–10 days, medium/high uncertainty. **Hygiene/publication:** global rules; preserve local app secrets and recovery independence. **Stopping point:** app release candidates with physical validation ledger; pause.

### GCU-09 — Switch 1 wake feasibility and isolated implementation

**Objective and deliverable:** either implement legitimate own-identity Switch 1 wake on the original ESP32 or establish the exact remaining RF/hardware prerequisite. **Prerequisites:** GCU-02 radio stability and GCU-04 recovery. **Implementation:** use existing controller-only/hybrid and SRAM diagnostic evidence; run discriminating read-only experiments before any ESP32 image proposal; keep Switch 2 path isolated. **Tests:** packet/state-machine, ROM/HCI feature and bridge target tests, fault injection and Switch 2 regression. **Emulation/physical:** actual RF timing, enrollment, wake and gameplay handoff require owner-assisted hardware. **Acceptance:** physically demonstrated Switch 1 wake/reconnect or an evidence-backed blocked classification; no speculative primary release code. **Effort:** 4–12 days plus physical experiments, very high uncertainty. **Hygiene/publication:** global rules; no identity cloning or pairing-secret publication. **Stopping point:** qualified isolated result or precise unresolved prerequisite; pause.

### GCU-10 — Performance and final integrated qualification

**Objective and deliverable:** one reproducible, recovery-backed integrated candidate with measured input/power performance and explicit manufacturer/platform acceptance. **Prerequisites:** GCU-02–09 results and separate deployment authorization. **Implementation:** optimize only measured bottlenecks; pin RP2040/ESP32/app revisions, release manifest, checksums and owner acceptance sequence. **Tests:** affected unit suites, complete target/app builds, virtual HHL, all supported report modes, sustained/fault/stress regression and exact package recovery. **Emulation/physical:** USB/BT latency distribution, current, wake persistence, supported consoles and owner recovery paths require physical tests. **Acceptance:** four release gates and physical acceptance are reported pass/fail/conditional with evidence; no untested feature is labeled production-ready. **Effort:** 5–12 days plus physical validation, high uncertainty. **Hygiene/publication:** global rules; final release and source must match. **Stopping point:** consolidated release qualification and Goal decision; pause unless the Goal is actually complete.

## Progress accounting and next invocation

**New GCU-05/GCU-10 regression, E14:** On the installed `1798360006 / 0xB005` pair, the Switch 2 Change Grip/Order menu disconnects the GCU, which then reconnects and takes player 1. The owner expects the same LED fade and shutdown as console sleep. Preserve the installed pair. Capture the menu's actual HID/GAP event before changing the reconnect policy; qualify an isolated source fix with sleep, transient-loss and startup controls, then include it in final physical acceptance. See [E14](enhancement/backlog.md).

E14 now also passes 19 compiled-target callback cases in each of two combined
enhancement builds (power-on wake or powered standby) after the emulator
fixture modeled the confirmed last-host prerequisite and boot-initialized
memory helper. The physical menu event is still unknown and the flag remains
off in the installed controller. See [combined option regression](qualification/change-grip-order.md).

The next E14 offline increment adds a separate, default-off RAM HID/GAP event
trace and read-only USB client. Its C sanitizer and client packet tests pass;
the 20,000-event two-writer/one-reader ThreadSanitizer stress passes;
two opt-in target builds match, the flag-off control builds, and 17 linked
callback cases pass in each variant. The opt-in
map places the ring in RP2040 NOLOAD RAM. The installed firmware is unchanged.
RAM may be lost on ship-mode shutdown, so the actual menu event and the
shutdown rule remain physically unresolved. See [trace limits](qualification/change-grip-order.md).

At creation, the new sequential roadmap was **0% completed**. GCU-01 through GCU-04 and GCU-06's offline increments are closed; GCU-05 has a qualified source correction but remains **Blocked** on physical acceptance. The completed planned-effort share is about **34%** (19.25 of 56.75 midpoint engineering days), without assigning invented fractional credit to the blocked chunk. The effort ranges were planning estimates, not measured time spent; substantial functionality predated this roadmap. This percentage is *closed roadmap increment scope*, not physical feature readiness, deployment readiness or actual hours consumed. Update the ledger and percentage after every completed chunk rather than treating ten chunks as ten equal units.

GCU-06 was **Completed as an offline opt-in source increment** under the owner's explicit direction; GCU-05 remains **Blocked**. The controlled GCU-05 A/B physical test reproduced a successful yellow-blink wake followed by a white-only startup with neither wake nor gameplay reconnection on `1798120004`. The exact-installed-source minimal patch was installed as RP2040 `1798360005`; the sealed-case Mac installer verified its application readback, preserved bootloader and settings, and running firmware identity. The owner's subsequent multiple battery-start tests found improved gameplay connection but no Switch 2 wake. See [the sealed-case qualification and failure record](qualification/closed-case-hotfix.md). This does not remove the fallback need for board-button recovery if a structurally valid application hangs before USB starts. At that point GCU-07 had not started; its later source work is recorded in the ledger above. To resume the outstanding GCU-05 gate, capture the transient wake radio signal, isolate the failed startup stage, correct it and repeat physical Switch 2 and HHL acceptance. Do not mark GCU-05 completed until repeated wake and automatic gameplay reconnection pass on the installed candidate.

**GCU-05 focused repair installed, wake acceptance pending:** A 180-second
passive Mac capture of `1798360005` saw no addressed wake beacon during a
white-only battery startup; the Switch was unavailable for that capture.
Read-only USB and ROM checks found the expected firmware pair, nine unchanged
settings blocks and a valid matching native/Classic console record. The
`1798360006` repair removes the fragile explicit-mode sample requirement only
when native and Classic host identities match and restores yellow indication
at successful HCI advertising enable. It was installed with the closed-case
app-only updater under owner authorization; image and protected flash readback,
post-boot versions, settings and native record passed. See [the focused repair
receipt](qualification/wake-repair-1798360006.md). A battery-powered RF check,
repeated Switch 2 sleep/wake/gameplay trials and HHL recognition are still
required. GCU-05 remains **Blocked**. Do not install GCU-06 or other enhancements
without the owner's additional approval.

The first post-install battery startup was observed by the passive Mac scanner
as a correctly addressed native wake-shaped BLE beacon at -54 dBm. The owner
observed yellow followed by white. After a full power-off and USB reconnect,
the Mac confirmed `1798360006 / 0xB005` and all nine private settings blocks
unchanged. The Switch 2 was away, so display wake and gameplay handoff remain
untested on `1798360006`. One observed beacon is not repeated wake acceptance;
GCU-05 remains Blocked.

**Current GCU-07/GCU-08 source continuation:** The opt-in authenticated
service now admits address-guarded `0xB2` host controls, with refusal of
unguarded forms before the settings task. Library `1e2ef49`, device `78ebfcf`
passed the production GATT sanitizer fixture, Swift codec tests and an opt-in
RP2040 target build; see [transport evidence](qualification/secure-host-control.md).
Device `7318c27` added a debug-only Mac/iPhone host selector that compares a
fresh, twice-read host list and firmware pair with the reviewed snapshot,
sends one guarded selection, and requires acknowledged readbacks. The complete
Swift suite passed 84 core tests (one owner-local skip) and two Apple tests;
focused host tests and both app release builds passed after the final UI
change. See [selector evidence](qualification/secure-host-selection.md).
Device `cd6e83f` added an interrupted-restore synthetic two-host trial; it
passed all five focused top-area sequence tests. This is offline evidence only:
GCU-04's `hosts-v1` install gate and GCU-05 wake acceptance remain closed.
E14 Change Grip/Order remains default-off pending its actual disconnect event;
the owner expressly did not authorize installing its candidate. Continue
other offline work without treating any source increment as a deployment
request.

The optional E14 RAM diagnostic now records HID channel closures through an
isolated pinned FLOSS callback, distinguishing the modeled channel-first
`0x16` path from direct ACL termination. Eight FLOSS simulator cases, the
sanitized trace ring, four client tests and two matching integrated target
builds pass. No firmware was installed. The actual menu event, RAM retention
after shutdown and behavior with a second controller remain physical gates.

The E14 shutdown candidate now uses that isolated FLOSS callback to cover a
peer-first HID channel close followed by local ACL `0x16` on the same Switch
handle. Twenty-four linked callback cases pass in the standalone and combined
opt-in builds; the flag-off and trace controls pass 17 each. The candidate
remains default-off, uninstalled and blocked on a real menu-event capture.

The GCU-08/E07 native views now offer a guarded A/X/B/Y remap editor for the
manufacturer's existing Switch input profile. It passed a production layout
guard, two focused and 108 full Core Swift tests (one optional owner-kit
skip), two Apple tests and both app release builds. This did not change
firmware or controller settings. HHL comparison, save persistence and
Switch 2 wake/input regression require physical validation. See
[qualification](qualification/native-switch-face-editor.md).

The same GCU-08/E07 app source now offers a guarded one-button editor for
D-pad, L/R shoulder, Start and Select outputs in the manufacturer Switch
profile. The HOME and trigger input slots are untouched. The production C
layout guard, two focused tests, 112 Core Swift tests (one owner-kit skip),
two Apple tests and both release app builds pass. No firmware or controller
setting was changed; HHL comparison, power-cycle persistence and Switch 2
wake/input acceptance remain physical gates. See
[qualification](qualification/native-switch-digital-editor.md).

The GCU-08/E07 native views now also edit the six existing HHL IMU sensitivity
bytes through a current private backup and guarded restore. The C layout
guard, two focused Swift tests, 110 shared Swift tests (one owner-kit skip),
two Apple tests and both app release builds pass. No firmware or settings were
written. Live BLE, HHL and motion response remain physical gates; see
[qualification](qualification/native-imu-sensitivity-editor.md).

**GCU-04 installer guard continuation:** The guided installer now checks the
fresh ROM top-area backup for a private ID 5 host-record header, even if the
selected manifest declares no `hosts-v1` record. A whole or torn header stops
the sequence before the radio ROM helper, and the check repeats before either
processor write confirmation. The 101-test release-preflight suite passes.
The installed pair is unchanged; private host restoration and physical ROM
qualification remain open.

**GCU-04 exact-package restore trial:** The 35-file owner-local package from
`75977c0` passed a checksum-checked, fake-ROM two-host restore with an
injected interrupted sector write and fresh-consent retry. The public
release-preflight suite passes 102 tests with one owner-local skip; the same
owner-local test passes when pointed at the package. It does not exercise
physical `picotool`/USB or qualify `hosts-v1` deployment.

**GCU-04 recovery continuation (2026-12-30):** The experimental top-area
restore rechecks the complete private top twice after owner consent and checks
each sector immediately before its write. Changed data revokes remaining
authorization. The 210-test release-preflight suite passes with five
environment-dependent skips, including fault injection for consent-time and
inter-sector changes. Commit `267e3aa2` is synchronized to the personal origin.
Physical full-area restoration and the `hosts-v1` installer gate remain open.

**GCU-08 Mac discovery continuation (2026-12-30):** The controller-centric Mac
workspace now scans read-only USB descriptors at launch and at five-second
intervals. A unique newly attached normal `GCU 1` triggers the existing
double-read capture once; confirmed detach clears stale state. Updater and
ambiguous modes remain untouched. Thirty-two focused Mac lifecycle, presence
and workspace render tests pass, as does the release Mac executable build.
The Swift debug-test link still emits a Homebrew libusb deployment-target
warning; the release app instead bundles pinned libusb 1.0.30 built with a
macOS 14 minimum target, verified in the bundled dylib load command. Physical no-button enumeration and
normal app acceptance remain open; no firmware or settings were written.

**Full-source integration rehearsal (2026-12-30):** A coherent build with the
optional host, profile, RGB, automation, secure BLE and power-on wake sources
linked twice from separate build trees with matching BIN/UF2 digests. Linker
FLASH is 491,164 B and linked RAM 137,644 B. The image is uninstalled and
cannot bypass host-record migration, runtime resource or physical console
gates. See [build evidence](qualification/integrated-options-20261230.md).
The same flag set plus Grip trace/visual also links twice with matching
digests at 494,812 B FLASH and 139,740 B primary RAM; it is likewise uninstalled.
The current optional source, including cross-mode face macros, shoulder
programming and the original-baseband power-command correction, links with
Grip trace/visual and disconnected timeout at 496,468 B FLASH and 139,748 B
primary RAM. Its exact hashes and physical limits are in the same build
evidence. The pinned HHL application passed 27 virtual production-handler
operations with these optional features; Mac workspace offscreen renders
passed 5/5 and were reviewed at multiple widths and appearances. Neither
result substitutes for live console, controller or Mac GUI acceptance.

**GCU-08 deadzone editor continuation:** Both native apps now use the
manufacturer analog block version `0x13` and the existing guarded restore
transaction for left/right center and edge deadzones. Exact untouched raw
values and all other calibration bytes are preserved. A production C layout
assertion, two focused Swift editor/restore tests, a production-handler
virtual-flash save/reboot test, the 86-test Core suite (one owner-local skip),
two Apple tests and both release app builds pass.
Live BLE save, power-cycle persistence and HHL round trip remain physical.
See [qualification](qualification/native-deadzone-editor.md).

**GCU-08 response-curve editor continuation:** The existing bound-backup and
guarded restore path now edits the manufacturer's left/right offset-encoded
joystick curves in the Mac/iPhone apps. It preserves untouched unset bytes and
all calibration. Production C layout assertions, 88 Swift Core tests (one
owner-local skip), two Apple tests, seven production-handler virtual-flash
tests and both release app bundles pass. Live BLE save, persistence and HHL
round trip remain physical; the installed firmware was not changed. See
[qualification](qualification/native-curve-editor.md).

**GCU-08 manufacturer deadzone precision:** The native editor now displays and
writes 0.1% steps, matching the official app while preserving untouched raw
values that fall between steps. The same bounded active-settings restore and
private-backup requirement apply. See [deadzone qualification](qualification/native-deadzone-editor.md).

**GCU-08 saved-profile rename continuation:** The native apps now use the
manufacturer RENAME command after exported active-settings and saved-profile
backups, two complete preflight INFO passes, explicit confirmation, a durable
task ACK and two complete readbacks. Any one saved profile may be named while
the active slot remains unchanged. Three Core transaction tests, a production
virtual-flash save/reboot test, the full Swift suite and both release app
bundles pass. The installed firmware lacks the optional profile snapshot, so
this source-only editor is unavailable there; live BLE and HHL round trip
remain physical. See [qualification](qualification/native-profile-rename.md).

**GCU-08 rename backup guard and GCU-10 report stress:** A profile rename now
rejects an exported saved-record archive if any of its four names differs
from the current manufacturer INFO list. The affected Core test, full Swift
suite (93 Core with one owner-local skip; two Apple) and both release app
bundles pass. The extracted production Bluetooth send callback also passed
8,192 deterministic congestion ticks under ASan/UBSan; successful sends carry
fresh input and `BUSY` leaves a retry pending. Neither test substitutes for
physical BLE configuration or input-to-console latency qualification. The
installed `1798360006 / 0xB005` pair was untouched.

**GCU-08 inactive-profile copy continuation:** The Mac/iPhone apps now use
HHL's existing COPY command only between two inactive saved records. Private
settings and saved-profile archives, exact double preflight records, the
manufacturer's deferred success ACK and two complete destination readbacks
guard the operation. Seven production virtual-profile tests, 95 Swift Core
tests (one optional owner-local skip), two Apple tests and both release app
builds pass. The installed firmware lacks B6; live BLE, HHL round trip and
physical persistence are unverified. No controller firmware was installed.
See [qualification](qualification/native-profile-copy.md).

**GCU-07 authenticated RGB threshold continuation:** The debug native view
now offers one authenticated B4 low-battery threshold SET after fresh,
twice-read settings and RGB snapshots match exported private backups. The
exact result and ACK are followed by two full RGB readbacks, including an
unchanged-rule check. The 96-test Core suite (one optional owner-local skip),
two Apple tests, production GATT callback ASan/UBSan fixture and both release
app builds pass. Live radio and HHL coexistence are not qualified. The
installed firmware was untouched. See [qualification](qualification/secure-rgb-threshold-edit.md).

**GCU-07 secure saved-profile route:** The optional level-4 GATT service now
admits the already implemented B6 snapshot and B7 inactive-profile restore
handlers with strict request framing. The production GATT sanitizer fixture,
14 virtual profile tests and two byte-identical opt-in RP2040 builds pass.
The native profile workflow still uses the manufacturer-compatible token
service; migration to this secure route and physical radio qualification
remain open. The protected installed firmware was not changed. See
[route qualification](qualification/secure-profile-route.md).

**GCU-07 secure saved-profile read:** The debug Mac/iPhone secure view now
backs up all four saved profiles after authenticated identity and two complete
manufacturer-settings passes. It reuses the existing two-pass B6 transaction
and exports a private device-bound `.hjpf` only after success. The secure
codec now matches the firmware's B6/B7 frame policy; Core wire/transaction
tests, the full Swift suite and both app builds pass. Live BLE transfer,
manufacturer coexistence and a guarded secure restore client remain open.
The installed pair is unchanged. See [qualification](qualification/secure-profile-read.md).

**GCU-07 authenticated active-profile preflight:** The experimental secure
route now reuses only the manufacturer's read-only `07 00 00` INFO request.
The debug native probe reads that reply twice after its saved-profile backup
and publishes the active index only when both match. The compiled GATT
callback, Swift suite, Mac/iPhone builds and two byte-identical opt-in RP2040
builds pass. Secure B7 restore remains unavailable in the app; live BLE and
firmware persistence remain physical gates. No image was installed. See
[qualification](qualification/secure-active-profile.md).

**GCU-07 guarded secure saved-profile restore client:** The experimental
Mac/iPhone debug view now compares imported and exported private `.hjpf`
archives, offers one changed inactive target with explicit confirmation,
reconnects and repeats firmware/settings/profile/active-index reads, then
drives the existing B7 transaction and two B6 durable readbacks. It refuses
insufficient ATT write length and treats an interrupted write as unknown;
the prewrite backup is invalidated after success. The full Swift suite and
both app release builds pass. This is source qualification only: live Apple
BLE, actual durable restore and HHL coexistence remain physical gates. The
installed controller was not modified. See [app qualification](qualification/secure-profile-restore-app.md).

**E09 USB report freshness:** An extracted-production-callback ASan/UBSan
fixture now compares the protected USB SOF/send path with current source under
identical modeled readiness, task and HID-send faults. Both callback bodies
and results match. No USB polling or input behavior changed; physical
input-to-console latency and jitter remain open. See [qualification](qualification/usb-report-freshness.md).

**E09/E12 scheduler signal claim:** A deterministic production-scheduler
fault test reproduced an ISR report signal being erased during cycle reset.
The source correction atomically claims both report and frame signals before
processing them. The old source loses the injected report; the current source
preserves it under ASan/UBSan. Default RP2040 target and two matching
fixed-timestamp builds pass; library source is `1904b91`. No installed image
changed, and physical timing remains open. See
[qualification](qualification/task-signal-claim.md).

**GCU-08 native haptic editor:** The shared app now guards the manufacturer's
motor strength and trigger-rumble bytes through the existing private-backup
and verified-restore workflow. Two focused tests, the full Swift suite and
both release app builds pass. The installed firmware was not changed;
physical BLE/HHL editing and motor behavior remain open. See
[qualification](qualification/native-haptic-edit.md).

**GCU-08 native startup defaults:** Both native apps now expose the existing
manufacturer wired and battery default-mode bytes through the guarded private
backup and restore flow. The production C layout guard, two focused Swift
tests, 104 Core tests (one optional owner-kit skip), two Apple tests, ad hoc
signed Mac bundle and unsigned arm64 iPhoneOS bundle pass. No firmware or
controller settings were changed. Physical boot selection, Switch 2 wake
retention and HHL editor coexistence remain open. See
[qualification](qualification/native-default-mode-editor.md).

**GCU-10 Wii motion report regression:** The production Wii adapter and vendor
packet encoder now pass deterministic Sideways IMU-to-`0x31`, IR-enable
`0x33` and stick-driven pointer movement tests
under ASan/UBSan. The eight-mode report suite passes; no firmware source or
installed image changed. Physical motion, IR and radio acceptance remain open.
See [report qualification](enhancement/report-serializer-tests.md).

**GCU-10 N64 axis boundary regression:** The production N64 serializer now
passes neutral, nominal and saturated stick-axis cases under ASan/UBSan while
preserving button fields. The eight-mode report suite passes. Physical ADC,
calibration and N64 bus acceptance remain open; no firmware was installed.

**GCU-10 Switch input boundary regression:** A production `0x30` packet test
now covers all ordinary buttons, centered/opposing stick axes and an invalid
mapper magnitude. It exposed a signed-to-unsigned conversion before the
Switch 12-bit clamp. The source fix preserves normal mapped bytes; the focused
and eight-mode ASan/UBSan suites and flag-off target build pass. Source and
tests only; physical stick calibration and Switch gameplay remain to verify.

**GCU-10 integration after the input fix:** Two opt-in GCU-R4K builds with
host routing, power-on wake, RGB, automation, secure BLE and the pinned FLOSS
durability/MTU patches match at UF2 SHA-256
`38fd1921e979ad4b629e7c2ff3039041adbc222595147dcd216ee5b0e1b05f63`
for `SOURCE_DATE_EPOCH=1798360008`. The build uses 473,900 bytes of
application flash and 137,464 bytes of RAM; 17 linked reconnect callback
cases pass. The E14 grip shutdown and diagnostic flags were **off**. This is
an offline integration check, not an installer package or physical release.

**GCU-08 native manufacturer RGB editor:** Both apps now guard the HHL base
animation, speed, brightness and idle-glow fields through the existing private-backup/verified
restore flow. The C layout guard, two focused Swift tests, 106 Core tests
(one optional owner-kit skip), two Apple tests, ad hoc signed Mac bundle and
unsigned arm64 iPhoneOS bundle pass. Firmware and controller settings were
unchanged; live LED current, persistence, HHL comparison and Bluetooth editing
remain physical. See [qualification](qualification/native-base-rgb-editor.md).

**GCU-08 native transaction gate continuation:** Manufacturer block and
host/profile/optional-setting reads, firmware-identity refresh, private backup
capture, saved-profile backup/restore and bound restore now reject every active client edit,
including host-priority, RGB-threshold and profile operations that their older
separate guards omitted. The identity refresh previously could clear a pending
face-sequence edit. This prevents an interleaved reply or edit from being
accepted as a coherent settings snapshot. Internal RGB edit readback remains
available after its acknowledgement. The client compiled, 112 Core Swift
tests (one owner-kit skip) and two Apple tests passed, and the ad hoc signed
Mac and unsigned arm64 iPhoneOS bundles built. A direct concurrent-edit test
and real CoreBluetooth callback ordering remain unverified. Firmware and
the installed controller are unchanged.

**GCU-08 edit-gate continuation:** Public host selection/classification/profile
and priority edits, profile switch/rename/copy, and turbo/face/RGB edits now
use the same client-wide pending-operation guard. Their former separate lists
could permit a second edit during an unrelated acknowledgement. Wire commands,
manufacturer configuration and stored data are unchanged. The Swift suite and
both release app builds pass; live overlapping-tap/callback behavior remains
unverified.

**GCU-08 native IMU calibration:** The shared Mac/iPhone view now reuses the
manufacturer's IMU calibration command after an exported private backup and
two complete preflight reads. It requires the delayed success reply, two
matching offset reads, SAVE_ALL acknowledgement and two complete final
settings reads. Only the known v`0x14` gyro offset bytes may change. Four
focused transaction cases pass; full Swift and both release app builds are
recorded in [qualification](qualification/native-imu-calibration.md). The
physical BLE flow, calibration quality and reboot persistence remain open;
the controller was not modified.

**GCU-08 native trigger calibration:** The shared Mac/iPhone view now reuses
manufacturer hover START_ALL/STOP after an exported private backup and two
complete preflight reads. The user samples both triggers; the app checks
the two trigger slots, saves once, and verifies all nine blocks twice. Four
focused transaction tests, 120 Core tests (one optional owner-kit skip), two
Apple tests and both app builds are recorded in
[qualification](qualification/native-trigger-calibration.md). Physical BLE,
ADC quality and reboot persistence remain open. Firmware and controller
settings were not modified.

**GCU-08 native stick calibration:** The shared Mac/iPhone view uses the
manufacturer analog START/STOP commands after a private backup and two full
preflight reads. It verifies both sticks' captured distances, restores the
original response curves before save, then verifies all nine blocks twice.
Core, C layout and both app build results are recorded in
[qualification](qualification/native-stick-calibration.md). Physical BLE,
calibration quality and reboot persistence remain open; the installed
firmware and controller settings were unchanged.

**GCU-08 existing Mac installer hardening:** The dedicated Firmware plan tab
already selected an owner-local package and ran a plan without the execution
flag. Its plan path now pins the source-generated installer launcher hash,
and its guided-update button requires the separate pinned launcher. Changed,
symlinked or oversized launchers are rejected. Focused exact-package tests
and app builds are in [qualification](qualification/native-installer-plan-ui.md).
The rebuilt tab loaded the owner package and displayed its read-only plan;
physical pair verification and any later installation remain separate gates.

**GCU-07 manufacturer delayed-command admission:** IMU calibration and the
timed haptic test now receive the dispatcher's original WebUSB session.
Stale commands do not start those operations, and delayed replies remain
bound to the original requester. Production command fixtures, compiled
WebUSB regression, 21 actual HHL virtual operations and both affected
target builds pass; [evidence and limits](qualification/webusb-calibration-admission.md).
Other manufacturer command callbacks and block writes remain open. E14
Change Grip/Order remains an uninstalled, default-off backlog item. The
installed controller and its settings were not changed.

**GCU-07 manufacturer block-write admission:** HHL settings slices now retain
their dispatcher's WebUSB session through the production block writer. A
stale queued slice cannot write after a same-port reconnect; a fresh slice
still writes. Sanitized production virtual tests, compiled WebUSB regression,
21 actual HHL virtual operations and ordinary/optional target builds pass;
[evidence and limits](qualification/webusb-block-write-admission.md). The
installed controller remains unchanged. Other manufacturer command callbacks
and live handoff timing remain open.

**GCU-07 immediate manufacturer commands:** Analog, hover and mapper commands
now retain the dispatcher's original session through admission and reply.
Production analog/hover virtual fault cases, compiled WebUSB reply ownership,
21 HHL virtual operations and both target variants pass; [evidence and
limits](qualification/webusb-immediate-command-admission.md). Mapper is
target-compiled but not runtime tested by the new virtual fault case.
Live transport behavior, physical calibration and remaining gamepad command
callbacks remain open. The installed controller is unchanged.

**GCU-07 gamepad command ownership:** The remaining HHL gamepad command
confirmations now retain the admitted session. Stale-session checks cover
reboot, mode, input hold, tournament and host-forget actions. Production
virtual fault injection for hold/forget, compiled WebUSB regression, 21 HHL
virtual operations and ordinary/optional target builds pass; [evidence and
limits](qualification/webusb-gamepad-command-admission.md). Hardware-side
handoff and physical HHL behavior remain open. The installed pair is unchanged.

**GCU-10 Wii Classic packet coverage:** A focused production adapter and
vendor encoder test now checks analog triggers, L/R click thresholds, stick
extremes and Classic extension placement in `0x32`, `0x34`–`0x37` and `0x3D`.
The ASan/UBSan case passes. [Report evidence](enhancement/report-serializer-tests.md)
remains offline only; physical Wii behavior is unverified. No firmware was
changed or installed.

**GCU-08 Mac recovery launcher check:** The existing Firmware plan tab now
pins the adjacent standalone kit's `Recover.command` before opening Terminal.
Six focused Swift tests cover the exact owner kit and altered/symlinked
launchers; the kit's 2,480-file verify-only pass and both app release builds
pass. [Evidence and limits](qualification/native-installer-plan-ui.md).
Physical ROM recovery remains unverified for this app workflow. No controller
write was performed.

**GCU-10 Wii mode transition regression:** The production Wii harness now
covers Sideways extension attach/detach edges, long Power hold isolation and
Classic-to-Upright wraparound. All eight ASan/UBSan report serializer cases
pass. This is modeled input and packet behavior; physical shutdown and Wii
radio acceptance remain open. See [report evidence](enhancement/report-serializer-tests.md).

**GCU-10/E09 scheduler registration boundary:** Overflow of the eight-slot
required or motion task list can no longer create an impossible report-ready
bit. The prior library reproduces the stall; the current library passes the
same ASan/UBSan test, existing scheduler and profile timing checks, and an
RP2040 build with protected wake flags. Normal task counts are below the
limit and remain unchanged. See [qualification](qualification/task-registration-capacity.md).

**GCU-07/GCU-08 authenticated release editors:** The guarded secure editors
already present in debug builds are now exposed in Mac/iPhone release source
behind a default-closed experimental disclosure. Its closed state scans with
the read-only request set. Both release bundles compile; the installed pair
has no secure service, so live pairing, manufacturer coexistence, export and
edit persistence remain physical gates. No firmware or controller settings
changed. See [native configuration](enhancement/native-config.md).

**GCU-10 combined scheduler link:** The scheduler overflow correction also
links with power-on wake, host routing/profile, RGB, automation and secure
BLE enabled, with E14 grip shutdown OFF. The uninstalled UF2 hash and target
size are recorded in [capacity qualification](qualification/task-registration-capacity.md).
This is integration evidence, not physical timing or recovery acceptance.

**GCU-07 release secure diagnostic:** The native Mac and iPhone release
views now offer an explicit read-only secure-service check with firmware-pair
and battery display. Optional secure editors remain debug-only. The 127 Core
tests (one owner-local skip), two Apple tests and both release app bundles
pass. The protected installed pair lacks this opt-in service, so actual Apple
pairing, bonding and radio coexistence require a separately authorized
candidate and physical test. See [secure service boundary](enhancement/secure-ble-service.md).

**Closed-case recovery and wake/Grip diagnostic checkpoint:** With the
installed `1798360006 / 0xB005` pair, the owner-authorized private-sector
trial changed one unused byte in an older 4 KiB record sector, verified it,
restored the exact sector, and confirmed the entire private 64 KiB, nine
settings blocks and both firmware versions unchanged on normal USB return.
This qualifies bounded private restoration from a booting application's
software ROM path; it does not prove recovery from a nonbooting RP2040.
See [physical binding and trial](qualification/closed-case-binding-20261229.md).

The optional `1798534800` wake/Grip diagnostic, including bounded charger
ship-command short-write retries, is built and packaged separately from the
protected installed pair. The exact closed-case package passed checksum and
manifest verification; its non-writing updater probe confirmed the installed
bootloader/private area and returned to normal USB with all nine settings
blocks unchanged. The fresh owner-only settings snapshot remains ignored.
The owner then separately authorized and completed one app-only diagnostic
installation. Normal USB verified `1798534800 / 0xB005`, preserved bootloader
and private flash, and all nine settings blocks. The owner-observed
second-cycle white-only wake failure and Change Grip/Order automatic player-1
reclaim remain open pending coordinated physical evidence. The diagnostic
WebUSB client was corrected for interleaved live input reports without another
firmware installation. See [diagnostic qualification](qualification/wake-grip-diagnostic-20261229.md).

**Mac controller studio continuation:** The current installed pair and
firmware work status are tracked in the newer
[firmware-completion roadmap](firmware-completion-roadmap.md). While physical
wake/Grip testing is unavailable, the Mac app now includes an original,
interactive front drawing based on the owner's private turquoise-shell photo,
local appearance choices, six hardware-accurate LED groups and simulated
rule/profile previews. A selected face or D-pad control now opens its exact
existing Switch mapping editor. Its source and offscreen visual evidence are in
[controller studio qualification](qualification/mac-controller-studio.md).
This is application-only work; `1798534804` remains uninstalled.

**Mac configuration functionality audit (2026-12-29):** The
[capability matrix](qualification/mac-app-capability-matrix.md) compares the
current native Mac application with the pinned HHL app and production firmware.
The Mac app now has source-level, guarded editors for fitted L/R trigger mode,
stick snapback and capability-gated axis inversion, plus decoded live input and
the manufacturer motor-test command. Offscreen disconnected-page renders and
Swift transaction tests pass. A separate native Mac USB page now
identifies the firmware and hardware and double-reads all nine manufacturer
settings blocks before private backup export and displays live inputs. Its C
read entry rejects mutation commands. The exact USB transport and block reader
passed a non-writing check against the connected `1798534803 / 0xB005` pair;
the live input decoder and public hardware inventory passed too (29 inputs,
six LED groups). An isolated, guarded same-device USB backup
restoration path and seven basic typed USB editors pass simulated save and
failure tests but have not been run on the controller. The critical remaining
application dependency is accepting physical save/persistence and connecting
the remaining typed editors to USB: the full-featured editor uses optional BLE
configuration, which
the protected installed diagnostic pair has not been shown to expose. Full HHL
per-mode remapping, hover thresholds, battery/PMIC
detail, gamepad identity and firmware progress still need work. No hardware
firmware or settings were changed for this source increment. Firmware wake and
Change Grip/Order remain separate unresolved physical defects.

**Mac USB editor increment:** The same guarded transaction now also receives
selected Switch face/D-pad/shoulder/menu mappings, analog trigger activation
and motion sensitivity. Stick-axis inversion is gated by manufacturer hardware
flags. The trigger codec checks physical analog inputs, fitted configuration,
Switch profile version and supported output codes before changing only its
mode and parameter bytes. Focused codec, stateful restore and offscreen view
tests pass. Full HHL per-mode remapping, calibration via USB, GUI physical
read/edit/save/restart acceptance and firmware progress remain open. The
installed controller was not written or flashed.

**Mac per-mode mapping increment:** A separate guarded USB editor now covers
digital-to-digital/D-pad output codes in the nine input profiles, filtering
SNES, N64 and Wii by the public hardware flags. It reserves physical HOME and
Power, rejects unsupported output codes and input-layout versions, and changes
only the selected five-byte slot's output-code byte. All nine profile offsets
pass source tests; Switch, XInput, GameCube and Steam profile reads passed on
the installed GCU without a write. Analog/stick mappings and newer gesture
outputs still need the manufacturer's full editor; ordinary USB save and
restart persistence remain physically unqualified.

**Mac IMU calibration increment:** The existing guarded IMU state machine now
has an exact-command native USB transport and a separate confirmation in the
USB page. A fresh private backup and public gyro detection gate the action;
the workflow checks the expected changed offset bytes, a single SAVE_ALL and
two complete final settings passes. Stateful success and failure cases pass
offline. The physical controller was neither calibrated nor written. Guided
stick/trigger USB calibration and a complete GUI physical acceptance round
trip are still pending.

**Mac haptic test increment:** The manufacturer motor test is available from
the USB page only after the public hardware inventory identifies a motor.
Its own C command gate permits the one nonpersistent pulse and rejects every
other request. Simulated positive and negative replies and gate tests pass;
the physical controller was not actuated.

**Mac guided calibration increment:** The native USB page now runs the
manufacturer's both-stick and both-trigger calibration state machines through
one retained connection, with explicit Start/Finish and abandonment guidance.
The exact four calibration commands have a separate C gate. Each workflow
checks fresh settings, validates sampled values, saves once and verifies all
nine blocks twice. Tests simulate success, stale backup and insufficient
travel. The installed GCU passed a read-only layout check, but actual
calibration and persistence still need a supervised physical GUI session.

**Mac firmware handoff increment:** The Firmware page now binds a fresh,
integrity-checked private settings export to the exact current USB read before
enabling its already verified standalone guided installer. After Terminal
opens, a separate USB read can compare the reported RP2040/ESP32 versions
against the selected target; cancellation or failure is explicitly possible.
The page still does not execute firmware writes or guarantee nonbooting
recovery. App tests, offscreen page rendering and the signed release build
pass; the physical installer was not opened and the controller was not
modified. Full installation progress and GUI/physical acceptance remain open.

**Mac profile INFO increment:** The USB read gate now permits only the
manufacturer's exact four profile INFO requests; it still rejects switching,
renaming and copying. The Mac USB page displays active slot and names from two
matching passes. Production parsing, malformed/torn reply and C gate tests
pass. The installed GCU physically answered all four INFO requests in a
read-only test. Profile mutation and GUI switching remain unqualified.

**Mac photographic studio and vertical workspace increment (2026-12-29):**
The Mac app now uses a controller-first vertical window and a centered
horizontal category strip. Original generated front renders cover all seven
official housing names, using the owner's private teal photo and HHL's
assembled gallery as references without publishing either photograph. Face
buttons and D-pad remain translucent white at rest; the six supported RGB
sources illuminate their actual surfaces, with a separate orange live-input
layer. The old schematic artwork and unverified shoulder/rear UI views were
removed. A bounded production USB input test read raw and stick modes from the
installed GCU without changing settings. Offscreen light/dark and size renders,
all-housing render tests, the full Swift suite and signed standalone app build
passed on 2026-12-29; exact live GUI behavior, physical RGB
matching and rear/shoulder references remain open. See
[studio evidence](qualification/mac-controller-studio.md) and the
[capability matrix](qualification/mac-app-capability-matrix.md). No firmware or
controller configuration write is authorized by this increment.

**Mac requested RGB frame increment (2026-12-29):** The application can now
display a versioned, read-only snapshot of the 12 physical LED-driver values
during its bounded USB input test. The RP2040 WebUSB handler and cross-core RGB
snapshot are opt-in and default OFF; the installed controller therefore still
shows an explicit simulation. Host-sanitized firmware dispatch and RGB tests,
the opt-in target build, Swift protocol and render tests, and the signed app
build passed. See [telemetry protocol and limitations](qualification/mac-led-frame-telemetry.md).
Physical USB/LED matching and gameplay timing remain unqualified. No firmware
or settings were written to the controller. Continue the full application
capability matrix; this increment does not close manufacturer parity.

**Mac native USB profile-switch increment (2026-12-29):** The manufacturer's
existing profile-switch command now has a separate exact USB mutation gate and
Mac UI. A fresh exported nine-block backup and matching current USB read are
required before the one command; a matching profile preflight, acknowledgement,
double profile readback, firmware and device identity check, and double
settings readback follow. Any uncertain result stops without an automatic
retry. Stateful success/stale/malformed tests and the native gate tests pass.
The physical app switch and power-cycle persistence remain outstanding; no
controller settings were changed during development. Rename/copy on the
installed USB firmware remain HHL-app workflows until separately qualified.

**Mac per-mode analog-to-button increment (2026-12-29):** The guarded USB
settings path now exposes analog trigger travel and stick directions as
sources for button/D-pad output in supported modes. The editor follows the
manufacturer's five-byte input slot and preserves static output and reserved
bits. Rapid and threshold modes use a conservative 3–97% setting range.
Tests compare every supported mode's changed bytes, hardware and version
rejections, invalid output/threshold handling, and an offscreen populated
render. The Mac catalog now includes pinned Switch and Wii flick output codes;
a host compile gate checks the exact manufacturer enum values. Physical GUI
save and power-cycle persistence remain unqualified. Analog-to-analog routing
and other advanced outputs still use HHL Gamepad Config;
this source increment does not change the installed controller.

**Mac per-mode analog routing increment (2026-12-29):** The same guarded USB
settings transaction now supports analog trigger/stick-direction sources to
firmware analog destinations in the fitted modes. It exposes full analog,
threshold, rapid trigger, output travel and activation travel. The catalog is
pinned against the manufacturer's mapper output types and C enum compile
checks. The GameCube analog-trigger resting minimum is enforced. Automated
tests verify that each supported mode changes only the
intended five-byte input slot, survives archive decode, and rejects unsupported
hardware, firmware layout and unsafe values. The visual editor has a simulated
render. Physical GUI save and power-cycle persistence remain outstanding; no
controller setting or firmware has been written for this increment.

**Mac per-mode button-to-analog increment (2026-12-29):** The guarded USB
settings path also prepares a digital button for a fixed-value analog
trigger/stick-direction output. The editor keeps output mode zero and leaves
threshold bytes unchanged; it enforces the GameCube analog-trigger resting
minimum. Byte-diff tests cover every analog-capable mode and reject mismatched
hardware, unsupported layouts and values. A simulated screen render is saved.
Physical GUI save, readback and restart persistence remain unqualified; the
installed controller has not been changed for this work. The existing digital
editor now accepts a current analog destination so that a button can be mapped
back to a button without discarding its preserved analog output value.

**Mac native USB profile rename increment (2026-12-29):** An exact, separate
manufacturer PROFILE RENAME command gate now supports the four fixed profile
names. The Mac page requires a fresh exported private backup and confirmation;
the client rechecks settings and profile INFO twice before sending one rename,
then verifies the acknowledgement, two profile reads and unchanged settings.
Ambiguous results never retry automatically. Stateful tests cover success,
stale data, malformed acknowledgement and invalid UTF-8-length names. This
source path has not renamed a profile on the physical controller; copy still
uses the compatible BLE service or HHL Gamepad Config.

**Mac native USB bounded profile copy increment (2026-12-29):** The app can
prepare a manufacturer PROFILE COPY only from an inactive source into the
current active slot, whose private settings it requires the owner to export
first. An exact four-byte USB gate, one-command execution, acknowledgement,
double profile readback and double settings readback are simulated and tested.
Uncertain results are not retried. Copy into an inactive slot remains delegated
to HHL or the compatible opt-in service because the installed USB interface
cannot independently back up that destination. This source workflow has not
changed physical profile records.

**Mac remap lifecycle regression (2026-12-29):** A stateful USB device
fixture now exercises the complete read → edit → guarded SAVE_ALL → double
readback chain for all four ordinary remap directions, then recreates the
transport from simulated persisted blocks and verifies the resulting private
archive. Calibration and unrelated settings blocks must match the initial
archive. This is a transport/configuration simulation; it is not a physical
GUI save or proof of controller flash endurance.

**Mac installer same-pair guard (2026-12-29):** Source inspection found that
the packaged planner emits no write when both selected pair names are equal,
and the guided owner launcher rejects that selection. The app now labels this
as a read-only check and disables its guided-update action for that case.
Actual same-image reinstallation is not implemented; it requires a separately
qualified forced-write plan and physical recovery acceptance, so it is not
presented as a working feature.

**Mac previous-package locator (2026-12-29):** The firmware center now keeps
at most five locations of packages that passed the trusted read-only plan in
app-local preferences. Reopening a location clears its prior verification and
requires a fresh manifest/package check, connected source-pair read and private
backup before the guided launcher can open. No package image, calibration or
pairing data is copied into application preferences. A moved or changed
package must be selected and verified again. This is a locator, not proof that
the controller ever ran a listed firmware version.
The macOS firmware page now compares post-update USB readback with the pre-install private backup: requested processor versions, original controller identity and all nine manufacturer settings blocks must match. Differences are reported by block name without revealing private contents. This is source and simulated-test qualified; the physical guided-install workflow remains untested and no controller write was made for this change.
The macOS USB hardware inventory now decodes the manufacturer's public radio part, startup response state, update support and radio version. Live Bluetooth connection parameters still require a separate firmware or transport interface.
The firmware center now keeps local per-controller USB version observations, keyed by a hash of the controller identity. An observed pair can select a matching entry in the selected package, but the app still requires fresh integrity checks and an exported private backup. This does not establish an installation receipt or enable same-image reinstall.
The macOS guided-update control is disabled while the unified installer's `--execute` gate rejects persistent writes. The app still offers read-only package plans and independent recovery access. Enabling installation requires qualification of the actual owner write path, not a UI-only change.
The Mac client's ordinary USB capture and guarded restore path now has stateful asynchronous client tests using the production reader/writer with simulated device state. Fresh-connection readback, stale-state refusal and a lost-save acknowledgement are covered; physical Mac GUI saving still awaits owner authorization and acceptance.
The Mac USB diagnostics page now reads and exports the existing opt-in 16-event wake/disconnect RAM trace. Its packet parser retries torn three-page reads, and the USB bridge permits only read-only trace requests. This does not create persistent reset/error history or alter the installed controller.

**Mac live analog trigger visualization (2026-12-29):** The controller tester
now draws L/R analog travel as an orange bar inside the photographed trigger
surface. It remains visually separate from RGB light and from the mechanical
click highlight. Production WebUSB downsampling supplies 7-bit travel, so this
display is a live diagnostic fraction rather than a calibration-grade 12-bit
measurement. Core report tests and an offscreen image comparison confirm that
travel changes the image while the click remains independent. A physical Mac
GUI trigger sweep has not yet been performed. No controller setting or firmware
was changed.

**Mac analog mapping copy/paste (2026-12-29):** The native per-mode input
editor can copy an analog draft's behavior, activation and fixed output level
between compatible analog controls without copying its output destination.
The copy remains app-local; it is not put on the system clipboard or written
to the controller. Paste rejects full-analog behavior onto a button output and
fixed levels below the GameCube trigger floor. A cross-mode archive test
confirms that a prepared paste changes only the destination's five-byte slot
and preserves other settings blocks. Actual save still uses the existing
private-backup, guarded USB write and readback workflow. Physical GUI save and
restart persistence remain unqualified.

**Mac focused analog input read (2026-12-29):** The manufacturer WebUSB raw
report exposes a full-resolution value and pressed bit for one selected input.
The native USB read gate now permits only the firmware's bounded volatile
focus command (`0x05 0x01`, code 0–35). The Mac diagnostics page offers fitted
analog controls from the static hardware inventory and shows their 0–4095
value during a bounded live test. It retains the latest raw button/trigger
sample while alternating raw and stick reports, instead of briefly displaying
"None" for a stick packet. Gate, decoder and stateful client tests pass; a
physical GUI focused-input sweep remains outstanding. This does not measure
gameplay latency or modify firmware or controller settings.

**Mac stick-processing plot (2026-12-29):** Shared diagnostics now draw both
sticks as live coordinates, with gray raw position and orange output after the
configured dead zone. The plot uses the manufacturer's 0–4095 WebUSB/BLE
report fields and appears in the native USB and authenticated configuration
diagnostics. An offscreen image comparison confirms that changing only the
post-dead-zone value moves its marker; the rendered image was reviewed at
`docs/qualification/screenshots/mac-stick-before-after-simulated.png` (synthetic
report). Physical GUI motion and calibration readback remain unverified. No
controller state was changed.

**Mac controller-to-USB mapping selection (2026-12-29):** Selecting a fitted
control on the photographed upper controller now preselects the corresponding
physical input in the native USB mapping editor. Selecting an analog trigger
or stick also preselects its bounded 12-bit input focus when hardware inventory
is available. The mapping is tied to the GCU-R4K input-code table; HOME and
Power remain excluded from editing. A synthetic offscreen rendering compares
two selected face controls and the core test checks the physical code map. See
`docs/qualification/screenshots/mac-usb-per-mode-east-selected-simulated.png`.
The actual GUI selection, save and restart lifecycle still require physical
acceptance; no controller settings were written.

**Mac photographed-control editor route (2026-12-29):** When a verified USB
settings snapshot is available, Map and Calibrate on the upper controller open
the native USB page and place the selected mapping or analog settings near the
top. The same guarded backup, confirmation, save and readback path remains in
force. Hardware inventory reads now use the injectable production transport,
allowing a stateful virtual GCU to exercise the actual connected view. The
offscreen light-appearance rendering at
`docs/qualification/screenshots/usb-selected-control-simulated.png` shows a
selected A input and its current Switch mapping; it is simulated, not physical
GUI acceptance. Targeted Mac lifecycle, layout and navigation tests passed.
The exact app signed build passed. No controller settings or firmware changed.
The follow-up guided-calibration route places the existing Start/Finish/Abandon
controls near the top when Calibrate is chosen on an analog control. It still
requires the current private export and follows the existing one-connection
transaction; the no-write simulated view is
`docs/qualification/screenshots/usb-selected-calibration-simulated.png`.
The private nine-block export is visible immediately before the focused editor,
so the reason its save controls start disabled is actionable without searching
the long USB page. Only one instance of the export control is mounted.
The Mapping and Calibration categories also show a route to their native USB
workflows whenever a verified connected snapshot exists; a pictured-control
selection is optional. The optional authenticated BLE editors remain available
for compatible future firmware. These are application changes only, with no
physical GUI save/power-cycle acceptance yet.

**Native USB notch editor (2026-12-29):** The existing source-qualified
`HojaNotchSnapSnapshot` now drives a Mac USB editor for each fitted stick's
validated notch slots. It displays physical versus output angle and the snap
zone, edits output angle/distance and snap only, and hands its bound target to
the existing backup-gated save transaction. The editor refuses incompatible
or reordered maps instead of silently changing calibration points. Core
validation and offscreen render tests pass; simulated previews at
`docs/qualification/screenshots/mac-usb-left-notch-simulated.png` and
`docs/qualification/screenshots/mac-usb-c-stick-notch-simulated.png` are not
physical acceptance. Full-map creation/reordering remains outside this
bounded editor, and no controller settings were changed.
The signed Mac app build passed. The complete Swift package suite after this
integration passed: 39 Mac tests (5 opt-in physical skips), 223 Core tests
(1 owner-package skip), and 10 Apple tests, with zero failures.
A subsequent stateful Mac-client test also ran this notch target through the
real USB restore workflow, a verified save acknowledgement, and a simulated
restart readback. It preserved the physical calibration angle. No physical
controller write was performed.
The angle plot also accepts direct pointer adjustment, constrained to the
validated range between neighboring output notches. The on-screen Stepper
remains available for exact and accessible adjustments; pointer geometry and
render tests pass. Physical drag and save behavior remain unverified.

**Mac inactive profile duplication (2026-12-29):** The profile page can select
the freshly exported current four-slot private archive as a source for an
inactive-slot copy. It uses the existing bounded B7 SRAM staging, address and
firmware binding, exported-backup comparison, acknowledgement and durable
readback path. The destination keeps its name. A same-archive cross-slot test
checks that only the chosen record changes. The installed diagnostic firmware
does not expose B7; physical copying on compatible firmware and restart
persistence remain unverified. No controller record was changed.

**Mac USB saved-console metadata editor (2026-12-29):** The native page uses
a read-only B2 probe to distinguish B1-only firmware from the optional host
control handler. On supported firmware it offers owner console
classification, Switch 2 wake choice, associated profile and connection
priority. Each address-guarded write requires a fresh private backup and host
list preflight, durable ACK and double readback. A lost ACK stops without
retry. Production C host tests, an opt-in RP2040 target build and stateful Mac
client tests pass. Installed 1798534803 lacks the optional commands; physical
GUI and restart acceptance remain outstanding. No device state changed.

**Mac mapping presentation and host-fixture correction (2026-12-29):** The
lower USB mapping panel now shows one selected button/analog route at a time,
preserving all four editors and default reset. A photographed-control
selection opens the fitted digital or analog route. Simulated button and
analog screenshots were reviewed after the render test passed. Separately,
the host virtual device now models owner classification as owner evidence;
the unconfirmed-to-owner test passes. These changes do not alter the
installed controller or its mappings. Physical GUI interaction remains open.

**Mac output ownership cue (2026-12-29):** The digital mapping picker warns
when another fitted input already uses the chosen output. It uses the
verified in-memory configuration snapshot and permits intentional duplicates.
A synthetic East/West conflict was reviewed in an offscreen render. No device
command or persistent write is involved.

**Mac live-test edit guard (2026-12-29):** The native USB settings and mapping
prepare controls now disable while the existing live input monitor owns the
USB connection. This matches the client transaction gate and avoids a
confirmation that cannot execute. No controller write occurred.

**Mac complete notch-output map (2026-12-29):** The native USB page can edit
several output directions, distances and snap zones in one candidate archive.
The physical calibration angles and measured input distances remain fixed.
The core refuses unordered, malformed or out-of-range maps before the parent
offers the usual backup-gated save. Core boundary tests, a stateful Mac USB
save/restart test and offscreen rendering passed. The app has not saved a
whole map to the physical controller; adding or removing calibrated physical
notches remains in the manufacturer's editor. The app's temporary mapping
preview is deferred: its current USB monitor can stop without ending the
firmware's preview session, so a cleanup path is required before exposing it.

**Optional per-mode USB input preview (2026-12-29):** The library's mapper
now supports an explicit volatile preview-stop command (20) alongside the
manufacturer's existing per-mode preview commands. The Mac USB bridge admits
only those temporary commands through a separate gate. The Mac client first
probes stop support and refuses old firmware before sending a mode command;
it sends stop again on normal exit, cancellation and input-stream failure.
Core command, bridge allowlist, stateful Mac-client success/old-firmware/fault
tests and a default RP2040 target build pass. This is source-only: installed
1798534803 does not support command 20, so the physical app will keep the
ordinary input tester and reject mode preview. Physical GUI mode preview and
firmware coexistence remain unverified; no firmware was installed.

**Mac firmware center USB mode warning (2026-12-29):** The firmware page now
offers a descriptor-only scan for one named normal GCU versus one named
`GCU 1 Update`, with explicit absent, multiple-device and inconclusive cases.
It claims no USB interface and sends no update, settings or reboot command.
Update mode triggers guidance to preserve the same USB port, private backup
and resume receipt and use the independent recovery kit; it is not treated
as proof of an interrupted write or nonbooting recovery. Classification and
offscreen firmware-page tests pass, and the signed Mac build passes. Actual
interrupted-update detection, reviewed resume and physical GUI acceptance
remain open. The unified write gate stays closed. No controller write occurred.

**Mac USB stream timing diagnostics (2026-12-29):** The existing live input
test now shows bounded recent Mac receive-interval statistics: minimum,
median, 95th, 99th, worst and intervals over 20 ms. Monotonic timestamps
are taken only for decoded manufacturer USB input reports; the first packet
after a raw/stick mode switch has no interval. A low-sample warning appears
until 100 intervals. Deterministic percentile/window tests, the stateful
Mac client test and a reviewed offscreen dark-mode rendering pass. These
numbers include Mac scheduling and are not gameplay or display latency.
Physical USB timing and GUI behavior remain unverified; no firmware or
controller settings changed.

**Portable fitted-control mappings (2026-12-30):** HJPP v2 extends the
existing appearance preset with an opt-in, canonical nine-mode mapping
payload. It binds exact firmware, public hardware capabilities and input
schema, and preserves destination pairing, calibration, HOME/Power controls,
names and other slots. HJPP v1 remains readable. A stateful Mac USB B7 restore
test, negative codec tests, production C layout assertions, the full Swift
suite and signed Mac build pass. Physical GUI import, manufacturer coexistence
and power-cycle persistence remain unverified. See
[qualification](qualification/portable-profile-mappings.md). The older 4807
source rehearsal predates this Mac update and remains do not install.

**Shared D-pad macro playback (2026-12-30):** Optional `GFM2` source extends
the existing B5 face-only cross-mode route to D-pad outputs and V4 D-pad
triggers in the five modes with matching mapped slots. Shoulder/trigger and
Wii/N64 paths retain their existing guard. The record schema is unchanged;
the Mac reads `GFM1` and `GFM2` separately. Sanitizer, production mode-policy,
Mac capability and full-option target build checks pass. Physical acceptance
remains open; see [qualification](qualification/shared-dpad-macro-offline.md).

**Mac mapping coverage reconciliation (2026-12-30):** The four guarded USB
routes cover each fitted, nonreserved digital and analog input and every
production output code exactly once across Switch, XInput, SNES, N64,
GameCube, SInput and Wii profiles. Existing source tests cover route bounds,
capability gates and guarded save; the USB-page render and per-mode suites
pass. The matrix now marks source UI/edit coverage complete for these two
rows while retaining unverified physical GUI save and HHL coexistence. The
source UI bookkeeping is 89% (59/66); that is not end-to-end completion.

**GFM2 shared-layout cancellation correction (2026-12-30):** V3 face-triggered
macro playback now cancels on a physical D-pad input in the shared report
layouts. The production assertion fails against the prior library and passes
with library `15b3d8b`. Sanitizer, mode-policy and serializer checks pass;
two full-option RP2040 builds match. The owner-local `gfm2-cancel` package
verifies all six hashes and Mac ZIP integrity and remains an uninstalled
offline rehearsal. No physical controller state changed.

**Unified current-pair package rehearsal (2026-12-30):** The owner-local
`Leviathan-Integrated-Plan-1798534807-gfm2-cancel` package now binds original,
installed 4805 and corrected 4807 firmware identities using the guarded
installer format. Its 55 file hashes, three-pair preflight, 217 installer
tests and exact Mac launcher test pass. The 4805-to-4807 path is deliberately
blocked by unqualified host-record restoration, and `--execute` rejects before
USB access. See [qualification](qualification/leviathan-unified-plan-20261230.md).

**Independent app/firmware provenance (2026-12-30):** A later owner-local
`app-provenance` plan keeps the exact 4807 Core image while packaging the
corrected Mac installer status UI. A signed app resource records its clean
source revision; the packager independently checks that revision and the RP2040
build revision. The 55-file plan, source/package tests and exact gate rejection
pass. No release or controller installation is authorized. The remaining
physical wake/Grip and private recovery gates are unchanged.

**Host-forget failure correction (2026-12-30):** A production callback test
found that a failed FLOSS bond deletion could still clear the manufacturer
Switch address/key. Library `d6d0d5f` now returns failure and retains those
bytes for retry; the previously pinned Classic delete durability patch reports
the storage error. Six callback/virtual-flash cases and affected radio/WebUSB
tests pass. Two full-option 4808 builds match at BIN SHA-256
`dcfa9696ea9a66dc8b9b05d733515c01f0e9d49990cd613e01747d9e72614ab8`.
The owner-local `4808-forget` unified package verifies the exact image and
recovery references but rejects all writes. The installed 4805 pair and
physical wake/Grip and recovery gates remain unchanged.

**Power-only Switch 2 startup correction (2026-12-30, source-qualified):** The
installed 4805 has both wired and wireless defaults set to Auto. Auto begins
in N64 on battery, so its original one-time wake hook runs before Switch
Bluetooth is selected. A controlled owner comparison failed with a brief A
hold and woke the Switch once when A was held through mode selection. The
library now dispatches the existing wake hook once when Auto reaches Switch
Bluetooth, including when Power alone was used. The original one-second
legacy poll window, other modes, USB and pairing gates remain in place; the
board still requires a matching own-identity native bond and safe battery.
The host dispatch test, sanitizer wake gates, Auto host-route test, full-option
target build and compiled wake/reconnect callback simulations pass. The
source-only 4809 full-option build uses 494,348 B flash and 137,684 B linked
RAM. It also enables the isolated Grip shutdown candidate in that offline
build; its exact Switch menu event and sleep/transient-loss behavior still
require physical acceptance. No firmware or settings were installed or changed
by this source correction. The owner requests no further console testing until
a consolidated release candidate is ready. Preserve 4805/B005 meanwhile.
The [4809 offline qualification](qualification/leviathan-4809-offline.md)
records the signed Mac build, exact integrated package, test results and the
still-enforced private host-record restoration gate. The controller has not
been flashed to 4809.

**Opt-in V5 macro configuration checkpoint (2026-12-30):** The library now
stages whole mode-specific macro records through B5/V5 with a USB/BLE-session
token, old-record compare, bounded chunks, CRC and production policy
validation. The settings task commits and confirms durable readback; V4 edits
cannot replace a committed V5 record. V5 bank activation requires reboot.
Sanitizer transaction tests and a full-option RP2040 target build pass at
505,724 B flash and 143,792 B linked RAM. The Mac bridge admits V4 reads and
V5 read-only snapshots while keeping V5 mutations out of its current editor.
The V5 Mac editor, private-record backup/migration and physical timing remain
open. This source increment is not in the frozen 4809 package or installed
4805/B005 pair. See [offline evidence](qualification/leviathan-v5-config-offline.md).

**V5 private snapshot export (2026-12-30):** The Mac app now reads B5/V5
metadata and every bounded chunk twice, rejects CRC or epoch changes, checks
unchanged device-bound HHL settings, and exports an integrity-checked private
`H5SQ` archive. The operation cannot write the controller. V5 editing and
restoration remain explicit gaps; this increment does not enable V5 in the
frozen firmware package or alter the installed controller.

**V5 editor codec checkpoint (2026-12-30):** The Mac core now has a typed V5
record encoder/decoder and mode-specific safety validator. A shared C/Swift
record fixture matches length and CRC; 8 sanitizer C tests and 3 focused Swift
tests pass. No V5 write UI or device mutation is exposed. Migration, guarded
editing, physical playback and release integration remain open.

**V5 staged Mac transaction checkpoint (2026-12-30):** A separate USB gate
accepts only bounded B5/V5 BEGIN, PART, COMMIT and CANCEL frames; ordinary
reads and the V1-V4 write gate remain separate. The core workflow requires a
current device-bound private archive, compares manufacturer settings, stages
one whole record, and verifies two durable readbacks after COMMIT. Lost replies
are uncertain and never retried. Stateful tests cover the 1,020-byte maximum
and failure cases; the Mac USB gate tests pass. The V5 editor UI and legacy
migration remain open; the installed
controller and frozen 4809 package are unchanged.

**V5 legacy migration source checkpoint (2026-12-30):** The Mac core can now
stage a first V5 record from a valid older record or an empty slot, using the
firmware-reported durable length/CRC and a fresh double-read legacy archive.
The source preserves every legacy profile value and rechecks device-bound
manufacturer settings. Stateful Mac and existing production C migration tests
pass. The app UI still hides the write; private recovery qualification and
physical acceptance remain open.

**V5 mode-specific editor UI checkpoint (2026-12-30):** The Mac app now shows
saved V5 assignments for supported hardware modes and edits bounded logical
steps with the production codec. It requires current device-bound settings
and V5 exports before presenting the guarded write confirmation. Focused
offscreen rendering and codec tests pass. Same-device, same-firmware archive
restore has a separate archive-bound transaction that can replace legacy
sequences; ordinary edits cannot. A stateful USB test and the production C
transaction test verify the distinction. Legacy-to-V5 migration UI, physical
macro playback and recovery qualification remain open; the installed firmware
is unchanged.

**4810 integrated offline candidate (2026-12-30):** The latest consolidated
RP2040 source build is `1798534810` with ESP32 `0xB005` unchanged. Two clean
target builds yielded identical BIN and UF2 images; linked wake and Grip models,
the 27-operation official HHL virtual-controller run, and affected release
preflight tests pass. The signed current Mac app is installed. The owner-local
physical candidate and read-only integrated plan contain the exact images and
recovery references. The exact guided launcher was corrected to stop after
planning because unified execution is disabled. The 4805/B005 controller was
not flashed, and Switch 2 wake, Grip, private restore and physical acceptance
remain open. See [4810 qualification](qualification/leviathan-4810-offline.md).

**V5 first-migration Mac UI (2026-12-30):** The existing production V5
transaction now has an owner-facing Mac path. The app first probes V5 support
without writing, requires fresh exported settings and legacy macro archives,
opens a mode-specific assignment editor, and repeats the source check before
one confirmed write and two durable readbacks. The 364-case Swift suite
passes. This is source readiness for a later V5-enabled image; the installed
4805 and 4810 physical candidate remain V5-off. Private restore and physical
playback acceptance still gate V5 release integration.

**RP2040 pair-transition integration (2026-12-30):** The first-host-record
4805-to-4810 shape now has a combined test using the production pair sequence
and HOJA updater codec against simulated flash. It verifies receipt creation,
full app readback, bootloader and private-area preservation, and target reboot.
The 228-case release-preflight suite passes without skips when the exact 4810
package and the separate legacy closed-case package are selected. The
unified write gate remains closed: the model cannot guarantee that a newly
flashed application will boot or replace the physical interrupted-write and
private restore qualification.

**4810 wake-window contract (2026-12-30):** The production RP2040 bridge
exchange passes ASan/UBSan with both five- and nine-second advertising
windows, two consecutive sessions and a failed enable followed by recovery.
The HLINK clock and radio are modeled; repeated Switch 2 physical wake remains
open. See [4810 offline evidence](qualification/leviathan-4810-offline.md).

**Mapped-input performance boundary (2026-12-30):** A new opt-in host harness
times production `mapper_get_input()` on identical synthetic input streams
with and without the turbo/V4 macro code enabled. The fixture checks matching
nonzero output and runs under ASan/UBSan separately. It measures the disabled
automation path only, excluding acquisition, report serialization, transport
and console latency. See [mapper benchmark](qualification/mapped-input-host-benchmark.md).

**V5 macro serializer boundary (2026-12-30):** The isolated production V5
player now reaches the production report encoders for all ten supported mode
layouts in eight sanitizer-backed tests, with an N64 analog-output case.
The complete mapper/scheduler/transport and private recovery paths are not
proven by this injection harness. The 4810 candidate retains V5 disabled.
See [V5 qualification](qualification/leviathan-v5-config-offline.md).
