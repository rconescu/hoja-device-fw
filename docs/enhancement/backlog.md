# Persistent enhancement backlog and blocker ledger

**2026-12-30 live checkpoint:** the currently connected controller was read
without a persistent write: `1798534805 / 0xB005`, nine manufacturer blocks,
profile INFO (four slots), and public 29-input/six-LED inventory. The branded
Mac client recognized the retained `GCU 1` USB identity. This qualifies that
read path only; it does not qualify GUI editing, automatic cold attach,
wireless configuration, persistent profile writes, wake or Change Grip/Order.
The full-option 4807 source image reproduced its hash in two target builds,
and the offline package profile check rejects a same-version default-feature
image. The prior 4806 rehearsal remains preserved.
See [release acceptance](../qualification/leviathan-release-acceptance.md).

**Offline host-forget correction, 2026-12-30:** the later uninstalled 4808
rehearsal checks the patched FLOSS bond-deletion result before clearing the
manufacturer Switch pair. A failed storage deletion now leaves the HHL
address/key intact for retry. Production callback and virtual ID 5 flash
fault tests, affected protocol tests, two reproducible target builds and the
read-only three-pair package pass. The installed 4805 pair is unchanged;
physical HHL Forget Host and private recovery qualification remain open.

**Product identity:** Leviathan is the custom firmware and app name for
HandHeldLegend GC Ultimate V1 (GCU-R4K). This branding work does not change
the installed `1798534805 / 0xB005` pair or close any physical qualification
gate. See the [brand guide](../brand/leviathan.md).

**2026-12-30 owner sequence:** Finish all independent firmware and Mac
application development before further Switch 2 physical testing. E02/E14
retain the installed 4805 diagnostic and exact physical plan but no longer
gate unrelated E15–E18 work. Switch 1 wake remains deferred. Do not flash or
write controller settings without separate authorization. This supersedes
the ordering sentence below; the prior diagnostic evidence remains valid.

## Firmware requirements added 2026-12-29

The owner's observed console is Switch 2. E10 Switch 1 wake is deferred, with
its source and evidence retained. The owner authorized and installed the
RP2040-only `1798534805 / 0xB005` diagnostic after preserving the `4803`
baseline. E02/E14 do not gate independent source work. This diagnostic
does not implement a wake or Change Grip/Order fix.

| ID | Status | Minimum implementation and qualification | Dependencies / safety gate |
| --- | --- | --- | --- |
| E15 Automatic Mac management | Partial foundation | Existing booting-application USB commands already enter the RP2040 ROM/updater and ESP32 ALTFLASH, and the Mac app can discover the ordinary `GCU 1` USB mode. Determine USB descriptor access in each other operating mode. Reuse current WebUSB commands for deliberate configuration, calibration, diagnostic, updater and normal-restart requests; add a capability-gated management interface only where existing descriptors cannot serve them. Mac app must identify current mode, request a validated transition and rediscover the same device. Test console enumeration and all wired modes. | E02/E14 stable; no hidden-button or A-held routine connection. Software entry is application-dependent, independent ROM recovery remains separate. |
| E16 Power startup and profile persistence | Partial source implementation | The existing four-slot global record reloads the last durable manually switched profile. Optional BA/2 now adds a Capture + Power single-button target alongside Capture + D-pad, queues one global-record write only when the durable choice changes, and preserves the BA/1 source format. Production virtual flash tests restart persistence, zero writes for repeat selection, torn-write fallback and missing selected-profile fallback to slot zero. The Mac editor probes BA/2 and falls back to BA/1. The BQ25180 ship-mode Power wake is hardware timed at approximately two seconds; measure the actual hold at the controller. Arbitrary single-button assignment remains unavailable because face/mode/recovery chords have priority. Complete physical timing, power-cycle and chord-precedence checks. | Preserve battery cutoff, manual ship mode, L/R + Plus and operating-mode gestures. The persistent selector remains uninstalled and must not be conflated with the installed wake diagnostic. |
| E17 Output-reactive RGB | Source implementation, offline qualified for USB, Classic Bluetooth, Joybus, NES/SNES word decode and dongle local slot admission | Optional post-mapper output staging, accepted-report transition latching and bounded RGB overlay are implemented. A capability-gated Mac editor uses the guarded RGB-block save path. Production turbo/macro-to-lighting transition integration, PIO word decode and the extracted dongle tick pass ASan/UBSan. See [qualification](../qualification/output-reactive-rgb-offline.md). NES/SNES physical PIO timing, full dongle peer/radio delivery, physical light/current/input timing, visible pulse behavior and HHL coexistence remain. | E08 input pipeline and E05 RGB rules; installed 4805 stays protected. No new firmware installation authorized. |
| E18 On-controller programming | Source implementation, awaiting integrated and physical qualification | Plus+Minus short/long arbitration; face turbo/rate/style edits; bounded V3/V4 macro recording and clear; Plus + digital ZL/ZR selects the mapped shoulder as a V4 macro trigger; Capture+source then target Switch remap. The on-controller remap writes one manufacturer-compatible active-profile record and leaves every other mode intact. Host sanitizers, virtual flash, target builds and a [graphical guide](../qualification/on-controller-programming-guide.md) cover the source. RGB cues show state, selection, enable/disable and result while yielding to critical indications. HHL short-chord coexistence, physical colors, gameplay latency, interrupted write and owner usability remain unverified. See [qualification](../qualification/on-controller-programming-offline.md). | E15/E16 profile path and E17 indication policy. Profile zero automation-off safety and recovery gestures remain authoritative. |

E16 Mac USB continuation: the normal USB page now uses the same BA/2/BA/1
capability gate as the optional BLE editor. The app offers Capture + Power
and four Capture + D-pad selectors, owner-private shortcut export, a distinct
bounded write gate and a single guarded save with durable ACK and repeated
readbacks. Stateful and bridge-gate tests pass. Installed 4805 has no BA
support, and no physical controller setting was edited.

Optional B5 V4 source now accepts one mapped Switch A/B/X/Y, D-pad or L/R
trigger for the existing bounded sequence, with a version-gated Mac editor,
private backup and durable readback. Analog ZL/ZR are excluded as triggers
until dual-stage suppression can be qualified. V3 on-controller face recording
remains unchanged. This is not all-mode macro support, and installed 4805
does not expose B5. The on-controller recorder now accepts D-pad targets and
clear gestures through the same bounded V4 record. See
[V4 qualification](../qualification/switch-macro-v4.md).
The settings-core save resolves the physical programming target to its
post-mapper Switch output and rejects ambiguous routes before writing.
The official HHL app's 27-operation production-handler virtual session now
retains a non-default V4 record through calibration, backup restore, record
wrap and restart with programming mode enabled. Physical HHL/console
coexistence is still open.
The `GFM1` optional source path also reuses face-only V3 and V4 sequences in
GameCube, Slippi, SNES, XInput and Steam Input; non-face steps stay Switch-only.
The subsequent `GFM2` source path adds face/D-pad-only V3/V4 sequences and
V4 D-pad triggers in those same modes. Shoulder and digital-trigger codes
remain Switch-only because their output slots differ by mode; Wii and N64
remain excluded.
The production face-mode policy and sanitizer tests pass. A separate
[opt-in V5 source candidate](../qualification/macro-v5-isolated-codec.md) now
loads mode-specific assignments once at startup, including Wii/N64 and analog
output, while retaining legacy profiles read-only. It is not enabled in the
frozen release. Versioned B5/V5 writes and a typed Mac-side serializer now
pass offline qualification, including one shared C/Swift fixture. Guarded Mac
legacy migration and physical acceptance were open at that checkpoint. A
separate Mac USB gate and guarded V5 transaction workflow pass stateful
success, stale-backup, rejection and lost-acknowledgement tests; no V5 mutation
is enabled on the installed controller. The app exposes V5-to-V5 edits only
after both private exports and explicit confirmation. A source-only
first-V5 migration workflow now covers existing V1-V4 records and empty slots
with firmware-reported CRC and preserved legacy values. The Mac UI now exposes
that workflow only after a read-only capability probe and fresh private
exports; its 364-case Swift suite passes. Private recovery qualification and
physical migration/playback remain open. See
[cross-mode qualification](../qualification/face-macro-cross-mode.md).

Evening checkpoint: the isolated V5 player-to-report boundary now passes
production serializer tests for all ten explicit mode layouts, including Wii
Nunchuk/Classic/Sideways and an N64 analog step. This does not establish the
whole mapper/scheduler/transport path or authorize V5 in the 4810 image.
Private-record recovery and physical migration/playback remain gates; keep
`FACE_SEQUENCE_V5=OFF` in the protected candidate.

The [resource inventory](../qualification/firmware-resource-inventory-20261229.md)
contains measured link-time RP2040 numbers and explicit runtime/ESP32
unknowns. These unknowns are release gates rather than estimates.

Power-policy source continuation: an optional `GID2` setting now reuses the
existing manufacturer gamepad reserved field for a disconnected, battery-only
ship timer. Its production task and guarded Mac edit pass offline tests; this
does not change console sleep, low-voltage protection or powered standby.
Actual current, timing and HHL persistence remain physical gates. See
[qualification](../qualification/disconnected-timeout.md).

Original-baseband compatibility correction: the shared RP2040 transport now
honors the existing ESP32 `RESET` and `CRITICAL` power codes through orderly
restart and the existing critical-battery warning state machine. The installed
HCI bridge does not issue those original-baseband codes; physical verification
on an original-baseband pair remains open. No battery thresholds changed. See
[qualification](../qualification/baseband-power-command.md).

E15 source-path finding: the firmware already supports an in-place,
application-requested USB format switch through `hoja_request_usb_mode()`
after a USB transport is active. It does not help a battery/wired-default
startup that never initializes USB. `boot_resolve_default()` can choose a
saved GameCube or N64 wired bus before USB enumeration; globally forcing USB
when VBUS is present could interfere with a legacy console plus charging
cable. The next implementation must first establish which startup modes
actually expose USB data on this board, then use bounded USB host detection
or a concurrent management endpoint only where supported. It must preserve
Joybus, Wii and Switch mode startup and not mistake external power for a Mac.
The [closed-case connection plan](../qualification/automatic-mac-access-preflight.md)
separates a cold, no-A USB start from attaching USB during running wireless
gameplay. Existing source predicts USB on the former with the saved wired
default Auto, while prior physical evidence found no interface on the latter.
No new transport is enabled until those cases and console-mode negatives are
qualified.

E15 Mac source increment (2026-12-30): the native USB page now offers one
explicit, temporary manufacturer USB format change between the two modes the
Mac bridge can rediscover: Switch Pro and Steam/SInput. A separate exact C
command gate, fresh settings and runtime recheck, one command, ACK, and
same-firmware/settings readback after re-enumeration guard the workflow.
Timeouts are uncertain and never retried automatically. Swift command/gate
tests, a stateful Mac-client reconnect lifecycle, and offscreen layout renders
pass. This does **not** make an already
running wireless controller expose a concurrent USB interface, nor establish
cold no-button Mac attach; the closed-case physical preflight remains open.

E15 Mac discovery continuation: the Mac app now watches for one uniquely named
normal GCU USB descriptor at launch and every five seconds. A newly attached
normal device triggers one read-only double-pass firmware/settings capture;
confirmed detach clears stale readback. Updater, ambiguous and inconclusive
scans never request a reboot, read or write. Discovery pauses during a live
input monitor or guarded configuration transaction. The attach state-machine and
stateful client-detach tests pass. This automates application discovery only
where the firmware already enumerates over USB; cold no-button and concurrent
wireless USB availability still require physical evidence and firmware work.

E06 recovery safety increment (2026-12-30): the source-only private top-area
restore now re-reads the complete 64 KiB twice after owner consent and compares
it with the pre-consent plan before writing. It also checks each target sector
immediately before its write and revokes any remaining write authorization on
failure. Fault injection covers a changed private top area during consent and
a changed later sector after an earlier write. The focused restore, picotool
backend and interrupted-install chain tests pass. This closes an offline stale
plan hazard; it does not qualify physical full-area restoration or reopen the
`hosts-v1` installer gate.

The current full optional-source integration rehearsal links at 491,164 B
application flash and 137,644 B linked primary RAM. Two separate builds
produced identical BIN and UF2 hashes. The installed pair remains unchanged;
this is not a deployable release. See [integration evidence](../qualification/integrated-options-20261230.md).
Adding the installed diagnostic's Grip trace and visual flags also links
reproducibly at 494,812 B flash and 139,740 B linked primary RAM.
The current optional source with cross-mode face macros, shoulder macro
programming, disconnected timeout and that diagnostic trace links at
496,468 B flash and 139,748 B linked primary RAM; exact digests and the
installed-4805 comparison are in the [integration evidence](../qualification/integrated-options-20261230.md).
This remains source-only. The official HHL virtual application passed 27
production-handler operations with the optional records retained; the Mac
workspace offscreen render suite passed 5/5 and its light/dark and window-size
images were reviewed. Neither check closes the physical wake/Grip, recovery,
power/current or live configuration gates.

E07 shared USB identity: the controller header now exposes the existing
read-only USB capture from every page and displays the exact RP2040/ESP32
versions after a verified read. The firmware center uses that same client
and private snapshot, so it cannot silently show a second unrelated device
state. A stateful virtual capture rendered the complete firmware workspace;
no settings or flash write was sent. Physical GUI confirmation remains open.

E07 matrix audit correction: configurable inactivity and powered standby were
missing from the 58-row app inventory. They are now tracked explicitly as a
firmware/software gap. The present source has fixed idle and standby timings;
the battery shutdown protection is a separate fixed safety mechanism.
Future optional policy work requires a bounded on-device protocol, migration
and power-consumption qualification. The Mac app does not show a fake control
for a setting that current firmware cannot persist.

E07 package source identity: the Mac firmware center now leaves its source
selection unmatched when an attached controller's exact RP2040/ESP32 pair is
absent from the chosen package. It disables planning in that state and asks
for a matching package instead of displaying a different pair as current.
Offline planning without an attached controller remains available. Core
selection and Mac render tests pass; the unified installer write gate remains
closed and no firmware operation occurred.

E07 physical control picker: the Mac's controller header now has an explicit
"Pick by pressing" action. It starts a bounded USB raw-input read, requires a
neutral sample, selects one newly pressed graphic control or trigger past half
travel, and stops
the monitor. HOME and Power remain outside the remapping selection. Chords
cannot select accidentally. Core edge-case tests and offscreen workspace
renders pass. The opt-in picker publishes each raw sample, so a brief press
is not hidden by the ordinary input tester's display throttle. Actual
physical button-to-selection behavior remains untested.
No persistent controller state is changed.

E07 USB editor availability: settings and mapping prepare controls now disable
during a live USB input test. The transaction client already refused writes
while monitoring; the UI now matches that guard instead of offering a button
that cannot complete. No controller command was added.

E07 digital mapping output ownership: the Mac picker now warns when another
fitted digital input already uses the chosen output in the selected mode. It
derives ownership once from the verified configuration snapshot and does not
reject intentional duplicates. A synthetic East/West collision appears in
the reviewed offscreen render. The feature sends no firmware command.

E07 mapping presentation: the Mac USB lower panel now presents one selected
button/analog routing editor instead of four full forms at once. A controller
selection opens its fitted digital or analog route; all four routes remain
reachable in a segmented picker. Synthetic button and analog renders pass
and were reviewed. This changes no mapping codec or controller state.

E07 host simulation correction: the virtual USB controller now records an
owner console classification as owner evidence rather than falsely claiming
USB protocol evidence. A new unconfirmed-to-owner test and existing guarded
workflow tests pass; no production firmware behavior changed.

E07 Mac USB saved-console metadata editor: B1 read remains available without
B2, while a new read-only B2 capability probe gates the optional editor. The
native Mac page can set owner-confirmed console type, Switch 2 wake choice,
profile association and priority using the existing address-guarded B2
handler. The private settings backup, firmware pair and complete host list are
rechecked before one write; ACK, two slot reads, whole-list and settings
readback follow. No automatic retry occurs after an uncertain result. The
app hides saved addresses and keys. Core, C gate and stateful Mac-client
tests pass; the installed firmware lacks the optional host commands and a
physical GUI write/restart still requires separate authorization. Switch 1
wake is not presented as a working option.

E07 Mac USB face-sequence editor: the source now offers one guarded B5 edit for
profiles 2–4 through the shared visual step UI. It requires both current
private backups, sends one packet through a separate bounded C gate, and
double-reads all four optional records plus the nine manufacturer settings
blocks. A missing acknowledgement or changed unrelated profile stops without
retry. Focused protocol, bridge and stateful Mac-client tests pass; the
installed firmware has no B5 and the real GUI edit/restart remains a physical
gate. No device write ran.

E07 Mac USB face-sequence backup: the optional B5 record now has an exact
read-only native USB route, two-pass record verification, before/after
manufacturer settings check and existing `.gcsq` export. Stateful Mac-client,
production gate and malformed/changed-record tests pass. The installed
diagnostic lacks B5, so live GUI export remains unqualified. The separate
guarded USB edit is recorded above. No controller write ran.

E07 Mac USB saved-console view and selection: the optional B1 host metadata route now has
an exact read-only USB gate and a two-pass native Mac reader. The USB page
shows console type, wake choice, associated profile and priority, hiding
addresses and pairing keys. A separate B2 gate permits only guarded manual
or automatic host selection, with fresh backup/host preflight and ACK/readback.
Tests cover a stable list, changed host, corrupt USB padding, stale selection,
lost ACK and unsupported firmware; the signed Mac bundle builds. The
installed controller does not expose B1, so live GUI qualification remains.
See [qualification](../qualification/mac-usb-host-read.md). No device write ran.

E07 Mac USB saved-profile interchange: the app now uses the already implemented
opt-in B6 firmware snapshot through a hard read-only USB gate to export all
four saved profile records. Two record passes, per-record CRC, before/after
nine-block settings reads and device/firmware binding prevent a mixed-epoch
archive. It also stages one inactive slot through the existing B7 firmware
handler after two owner-private exports and fresh record/settings preflight.
Stateful source tests cover padded USB reports, changed records, settings
changes, corrupt padding, durable restore and a lost commit acknowledgement;
the full Swift suite and signed Mac build pass. The installed firmware lacks
B6/B7, so GUI and physical export/restore remain unqualified. See
[qualification](../qualification/mac-usb-profile-export.md). No device firmware
or settings write ran.

E06 closed-case operating rule: on installed `1798360006 / 0xB005`, USB
software entry into RP2040 ROM, read-only record access and software return
to normal firmware passed. A separate exact-package probe also double-read
all 64 KiB of private top flash through that software-entered ROM, matched
the fresh private capture and reverified normal firmware/settings afterward.
The application-dependent ESP32 ALTFLASH/CH340 ROM flash-ID probe and
external-Power return also passed. The working controller
must remain closed; SW14/SW15/SW16 are reserved for a controller that cannot
boot. Unified installer execution remains disabled: its source backend now
uses the software ROM and HOJA updater paths. Generic RP2040 interrupted-write
resume now passes source and exact-package simulations, but it remains
physically unqualified and the historical package lacks the new target
metadata. Radio-changing mixed-pair recovery remains blocked. See the
[pair backend evidence](../qualification/closed-case-pair-backend.md). A full
private top-area ROM write/readback remains
unqualified and needs separate flash authorization. The owner package now
includes an experimental software-entry private restore wrapper whose exact
package and interruption paths pass offline; it is not physically cleared
for a sector write. These software paths do
not prove recovery from nonbooting application firmware. See the
[firmware roadmap](../firmware-completion-roadmap.md) and
[FW-01 recovery evidence](../qualification/fw-01-recovery-rebaseline.md).

E10 Switch 1 repeated wake policy: after a clean bridge return, the
isolated controller-only session now requires a quiet gameplay radio before
clearing old timing and host data and admitting another wake cycle. A failed
handoff still requires reset. Two-cycle ASan/UBSan policy, eight pinned-link
input tests and a linked ESP32 controller-only image pass; the raw radio
backend and physical revision/timing proof remain absent. See
[controller-only research](switch1-controller-only.md). No controller write
ran, and E14 Change Grip/Order remains disabled.

E04 joined Auto routing: an ASan/UBSan fixture now executes extracted
production HHL Auto and HAL sweep functions together. It verifies two-host
failure progression to Wii, sole-secondary success and bounded stuck
teardown; the separate HAL route suite also passes. Radio, flash and timers
are modeled, so full-board and physical multi-console qualification remain.
See [host selection](host-selection.md). No firmware was installed, and E14
Change Grip/Order stays disabled.

E07 native notch tuning continuation: the existing guarded Mac/iPhone
one-notch editor now allows output angle and output distance alongside snap
width. It never moves physical input angle or calibration distance, refuses
maps that may reorder under either firmware sorter, and preserves bytes for
unchanged rounded display values. Three focused tests, the 127-test Swift
Core suite (one owner-package skip), two Apple tests and both release app
bundles pass. Arbitrary map editing remains in the official HHL application;
live BLE, stick feel and persistence remain physical gates. See
[qualification](../qualification/native-notch-snap.md). The controller was
not modified; E14 Change Grip/Order remains OFF and uninstalled.

E13 official manufacturer mapper reset follow-up: the pinned HHL browser app
now passes 27 operations against production mapper/configuration handlers,
including Switch/GameCube default reset and readback. The generated-enum
lookup in the test was corrected so its left-trigger calibration slot check
actually runs. The same 27 checks pass with optional RGB, turbo and face
sequence and host-profile sources linked together. The production C test
also covers all nine default mapping profiles. This remains virtual, not
physical HHL acceptance. See
[qualification](../qualification/mapper-default-output-types.md). No device
write ran; E14 Change Grip/Order is still OFF and uninstalled.

E07 secure native probe lifecycle: its manual stop, failure and success paths
now hold the same matching-peripheral disconnect fence as the ordinary Mac/
iPhone client. Reconnect stays blocked until Core Bluetooth closes the old
link. Full Swift tests and both app builds pass; live callback ordering and
authenticated radio behavior remain unverified. See
[qualification](../qualification/native-bluetooth-disconnect-fence.md).
No controller write ran. E14 Change Grip/Order remains OFF and uninstalled.

E13 manufacturer mapper defaults: production handler fault testing exposed a
four-byte enum array read through a byte pointer. The default helper now uses
the enum pointer type, and the production virtual test checks stale-session
rejection plus joystick/D-pad/digital defaults. This is an uninstalled source
correction requiring physical HHL mapping regression. See
[qualification](../qualification/mapper-default-output-types.md). E14 remains
default-off and uninstalled.

E07 native app connection lifecycle: Mac/iPhone Core Bluetooth disconnect now
waits for the matching terminal callback before another scan or connect; an
overdue cancellation fails closed with a restart instruction. Full Swift
tests and both app builds pass, but live callback ordering remains a physical
app test. See [qualification](../qualification/native-bluetooth-disconnect-fence.md).
No controller firmware or settings changed. E14 Change Grip/Order remains
default-off and uninstalled.

E06/GCU-08 Mac recovery entry: the app now pins the exact owner-kit
`Recover.command` before opening it in Terminal, matching its existing
guided-updater launcher check. The owner-local launcher passes; altered and
symlinked copies are rejected. Six focused Swift tests, both app builds and
the kit's 2,480-file verify-only run pass. Actual hardware recovery remains
physical. See [Mac installer qualification](../qualification/native-installer-plan-ui.md).
No device write ran.

E08/E12 Wii report coverage: the production adapter and packet encoder now
pass a focused Classic Controller test for both analog triggers, click
thresholds, opposite stick extremes and extension bytes across `0x32`,
`0x34`–`0x37` and `0x3D` layouts under ASan/UBSan. This closes those offline
packet-field cases; actual Wii hardware behavior remains open. See
[report qualification](report-serializer-tests.md). No firmware changed.

E13 gamepad command ownership: HHL gamepad commands now retain the original
WebUSB session for admission and confirmation. Reboot, mode, hold, tournament
and host-forget operations recheck ownership before their state change. A
same-port reconnect fault test rejects stale HOLD_INPUTS/FORGET_HOST and
accepts fresh commands; WebUSB regression, 21 actual HHL virtual operations
and both target builds pass. Live hardware-side handoff remains open; see
[qualification](../qualification/webusb-gamepad-command-admission.md).
No device write ran. E14 Change Grip/Order remains default-off.

E13 immediate manufacturer commands: analog, hover and mapper commands now
use the dispatcher's original WebUSB session for admission and confirmation.
Production analog/hover stale-session tests, compiled reply routing, HHL's
21-operation virtual workflow and ordinary/optional target builds pass.
That original 21-operation virtual run used a mapper stub; the later
production-mapper run covers 27 operations. Live mapping and transport handoff
remain unverified. See [qualification](../qualification/webusb-immediate-command-admission.md).
No device write ran; E14 Change Grip/Order stays default-off.

E13 manufacturer block-write admission: queued HHL settings slices now carry
the original WebUSB session through the production block writer. A simulated
same-port reconnect rejects stale slices and accepts a fresh one. Sanitized
virtual production code, 21 actual HHL app operations, WebUSB regression and
ordinary/optional target builds pass. Live handoff and other manufacturer
command callbacks remain open; see [qualification](../qualification/webusb-block-write-admission.md).
No controller update ran. E14 Change Grip/Order stays default-off.

E13 calibration command admission: the HHL IMU calibration and haptic test
handlers now receive the original WebUSB session. Stale admission cannot
start either operation, and delayed confirmations retain their original
requester. Production command fixtures, HHL's 21-operation virtual workflow,
WebUSB regression and ordinary/optional RP2040 builds pass. Live transport
handoff and other manufacturer callbacks/block writes remain open; see
[qualification](../qualification/webusb-calibration-admission.md). The E14
Change Grip/Order fix stays default-off and was not installed.

E13 manufacturer SAVE_ALL continuation: the WebUSB admission ticket now
reaches profile save and its delayed acknowledgement. A simulated same-port
reconnect rejects the stale save with zero record writes; a fresh save and
HHL's 21-operation virtual workflow pass. Ordinary and optional target builds
pass. Block writes and other manufacturer callbacks remain open; see
[qualification](../qualification/webusb-save-admission.md). No device write
ran.

E13 command admission continuation: the WebUSB dispatcher now carries its
original session through manufacturer profile and optional host/RGB/turbo/
sequence/profile handlers. A forced handoff fails on the prior dispatcher and
passes on the corrected source; production handler stale-session cases,
sanitizers, 21 official HHL virtual operations and ordinary/optional RP2040
builds pass. Manufacturer writes and callback paths still need review; see
[qualification](../qualification/webusb-command-admission.md). No controller
update ran.

E13 manufacturer read ownership: fingerprint, configuration/static block and
saved-profile snapshot replies now retain the requesting WebUSB session.
Forced handoff cases, sanitizer-backed production WebUSB tests, seven profile
virtual tests, 21 official HHL app operations and ordinary/optional RP2040
target builds pass. Live transport handoff, already queued packets and other
optional command paths remain open; see
[read-session qualification](../qualification/webusb-read-session.md). No
controller update ran.

E07 native notch snap width: both apps can now edit one enabled notch's snap
zone through a fresh bound private backup and the guarded manufacturer restore.
The editor rejects maps that could reorder under either firmware sorter;
custom angle and distance editing stays in HHL. Core, layout and app-build
checks pass. Live BLE, physical feel and reboot persistence remain open; see
[qualification](../qualification/native-notch-snap.md). No device write ran.

E12 stick accuracy: the optional source now sorts enabled calibration slots
by physical input angle, as the lookup requires. The prior output-angle sort
fails a crossed-notch regression; the corrected production functions pass
ASan/UBSan and target builds. Physical custom-notch and manufacturer angle
editor tests remain release gates. The installed pair was not changed; see
[qualification](../qualification/stick-angle-order.md).

E13 final bulk-reply handoff: direct and deferred configuration replies now
recheck session ownership at the final send boundary. Production fault
injection, sanitizers, 21 official HHL virtual operations and default/secure
RP2040 builds pass. Already queued transport packets and live radio
coexistence remain open. No image was installed; see
[source ownership](../qualification/webusb-source-ownership.md).

E13 final input send: reconnecting BLE and dongle sinks now check the
captured session at their live-input send boundary; BLE also uses a captured
connection handle. Sanitizer-backed production fixtures, 21 official HHL
virtual operations and protected/secure target builds pass. A packet already
in the radio queue and physical coexistence remain unverified; see
[source ownership](../qualification/webusb-source-ownership.md).

E13 readiness continuation: the live WebUSB stream now invalidates cached
transport readiness on a new sink session or a stream stop/restart. The prior
source failed both fault controls; sanitizer-backed production tests, HHL
virtual app and protected/secure target builds pass. Physical radio handoff
remains open; see [source ownership](../qualification/webusb-source-ownership.md).

E13 live-input handoff: the production WebUSB stream now captures one sink
session for readiness and report sending. Forced handoffs into a settings-only
sink or a different streaming owner no longer dereference the new sink or send
an old input report to it. ASan/UBSan, ThreadSanitizer and both affected target
variants pass. In-flight transport send and live radio coexistence remain
physical boundaries; see [source ownership](../qualification/webusb-source-ownership.md).

E10 controller archive boundary: the pinned CSB indication handler has
statically verified input-field accesses and data offset, but no type
metadata or proven raw RF descriptor/timestamp contract. Seven archive-input
tests pass. No radio code or installed firmware changed; see
[ROM boundary](switch1-rom-boundary.md).

E10 archive-hook qualification: the isolated ESP32 controller probe can now
check the two live ACL handoff function-table entries against independently
disassembled offsets in the pinned controller archive. Its target build and
source/link receipt passed; it was not flashed or run. This narrows a future
revision-specific diagnostic but leaves the raw RF backend and Switch 1 wake
unimplemented. See [ROM boundary](switch1-rom-boundary.md).

E04 Auto-slot continuation: the optional HAL now lets HHL Auto recognize a
usable saved secondary Switch host when the legacy pair is empty, attempts
the bounded secondary host list during Auto's Switch turn and advances to the
next manufacturer mode only after that list fails. A stalled HID channel
no longer lets its prior ACL timer terminate the next host's page.
Source-extracted routing
ASan/UBSan, pinned FLOSS callback/simulator and ordinary, combined optional
and manual-only target builds pass. No new image was installed. Physical
multi-console handoff remains open; see [host selection](host-selection.md).
Before enabling multi-host Auto in a release, include the E14 Change
Grip/Order player-slot check alongside ordinary sleep and transient-loss
reconnection. Its physical disconnect signal remains uncaptured.
The source-extracted HHL Auto plus HAL host-availability integration test
passes under ASan/UBSan; the pre-fix source fails its secondary-only case.
It covers failure progression to Wii/Steam without claiming live radio timing.

For execution order, start with [docs/development-roadmap.md](../development-roadmap.md). This file retains the detailed evidence and blocker ledger. The owner has authorized continued offline development through the remaining backlog; persistent firmware writes still require separate authorization.

Status values: `done`, `active`, `queued`, `physical`, `blocked`. Each item remains open until its listed evidence exists. The currently installed diagnostic pair is `1798534803 / 0xB005`; preserve it, the earlier `1798360006 / 0xB005` baseline, and private settings. Do not install this backlog's fixes without separate authorization.

Owner-observed E14 acceptance target: opening Switch 2 Change Grip/Order while
the GCU is connected must let the GCU fade its LEDs and shut down, leaving the
player slot free for a different controller. It must not immediately page the
Switch and reclaim player 1. A later deliberate A + Power startup must still
reconnect normally. Capture the menu's actual disconnect event and compare it
with console sleep and transient radio loss before selecting a rule. The owner
explicitly deferred installation of this fix; keep it in the backlog while
other offline engineering continues.

E14 diagnostic continuation: the default-off Change Grip trace now records
owned HID channel closures before the eventual ACL reason, using an isolated
pinned FLOSS patch. Simulator, sanitizer and target-build evidence are in the
[E14 qualification](../qualification/change-grip-order.md). The installed
controller is unchanged; the menu's real disconnect event is still unknown.
E14 source continuation: an additional default-off shutdown branch handles an
explicit host HID virtual-cable-unplug before FLOSS reports its ensuing local
`0x16` close. The pinned FLOSS simulator passes 9/9 cases with and without
the isolated channel patch; compiled RP2040 callbacks pass 27 option-on and
18 flag-off cases. This is a modeled candidate, not proof of the actual
Switch menu signal, and it was not installed. See [E14 qualification](../qualification/change-grip-order.md).
The supported candidate-without-wake build also revealed and fixed a
missed-HID-callback path that left its connected flag set after GAP shutdown.
Its 24 compiled callback cases pass; the installed wake path was unchanged.
The E14 callback fixture now models FLOSS bond deletion before a
virtual-cable-unplug control callback. Optional exact-bond multi-host routing
then shuts down with the grip rule off, while the legacy HHL slot still makes
one stale page attempt. Both 18-case flag-off compiled-target suites pass;
this does not establish what Change Grip/Order sends. A simple delayed
`hoja_shutdown()` cannot preserve a readable USB trace because transport
deinitialization precedes ship mode. The physical menu signal remains the
release gate.
The RAM trace also cannot assume simultaneous Mac WebUSB and Switch wireless
gameplay: these use exclusive transport initialization. A new flash record ID
would exhaust the copy-on-write spare sector in a fully enabled build, and
reusing an ID risks private settings. No persistent trace or layout change
was introduced; see the [capture audit](../qualification/change-grip-order.md).

Record-pool rollback fix: GCU builds now keep IDs 0–10 visible even when
turbo or face sequences are disabled. The prior flag-dependent scan could
reuse a valid optional record's sector for an unrelated settings save.
The production-HAL virtual flash regression and target builds are recorded
in [record-schema qualification](../qualification/record-schema.md). This is
source-only; the installed pair and owner settings were not touched.

E06 private-host guard now detects an ID 5 field or host payload signature
even when the other record-header bytes are damaged. The previous exact-header
check missed these cases. The source preflight suite passes 103 tests with
one optional package skip; `hosts-v1` restoration remains physically gated.
E06 rollback capacity guard now checks manifest-declared RP2040 record ID
capacity and scans the private ROM backup for latent ID 9/10 headers before
either flash prompt. An older target cannot silently reuse those sectors.
The source-only preflight suite passes 108 tests with one optional package
skip; the existing firmware and private records were not modified.
E06 post-transition check now rereads optional RGB/turbo/sequence records
supported by both source and target after the target boots. A simulated
postwrite mismatch stops before acceptance. All 109 release-preflight tests
pass (one owner-local package skip), and the exact 35-file plan-only package
passes its checksum check. The private host-record restore gate remains
closed, and no controller firmware changed.
E14 has a separate default-off visual disconnect diagnostic that uses one
power LED blink to classify the strongest HID/GAP event observed in 750 ms.
It requires no trace flash record and never delays battery shutdown. The
actual Switch menu event still needs a separately authorized physical trial;
the candidate shutdown rule remains off. See the
[E14 diagnostic](../qualification/change-grip-order.md).

E06 installer guard: a fresh RP2040 top-area ROM backup now stops a firmware
transition if it contains an ID 5 host-record header, even if an older manifest
omits `hosts-v1`. Torn headers also stop the transition. The check repeats
before processor consent; 101 release-preflight tests pass. Private host
restoration and the physical recovery gate remain open.

E06 closed-case radio maintenance: the owner-attended CH340 helper now admits
the installed RP2040 `1798360006` and selects the separately verified private
snapshot from before its installation. Five focused helper tests and a local
nine-block snapshot integrity check pass. Its `1798360006` USB mux and ESP32
ROM probe still require physical qualification. No controller flash ran.

E06 private-state comparison: a read-only owner-local tool now compares the
newest CRC-valid payload for every existing record ID across two private top
dumps, without printing keys. Complete 64 KiB inputs also compare the four
reserved settings/Bluetooth sectors byte-for-byte. Newly created optional
records are permitted. Nine synthetic inspection tests pass. The comparison
does not restore data or qualify the `hosts-v1` release gate.
The exact 35-file owner-local package also passed a synthetic interrupted
two-host top-area restore and fresh-consent retry through its packaged Python
entry point. Physical ROM restoration and the `hosts-v1` gate remain open.

Latest E07 native mode editor: both Mac and iPhone views now offer guarded
separate wired and battery startup defaults using the existing HHL gamepad
block. The production layout guard, two focused tests, full Swift suite and
both platform release bundles pass. This is application source only; the
installed firmware and settings were not changed. Live startup and official
HHL coexistence remain physical gates. See [qualification](../qualification/native-default-mode-editor.md).

Latest E07 Switch mapping editor: both native views now guard A/X/B/Y output
remaps within the existing HHL Switch input block. The production layout
check, focused/full Swift tests and app release builds pass. Firmware and
settings were untouched; live HHL comparison and wake regression remain
physical gates. See [qualification](../qualification/native-switch-face-editor.md).

Latest E07 digital mapping: both native views can now edit one D-pad,
L/R shoulder, Start or Select output in the same HHL Switch block. HOME and
trigger input slots remain outside this editor. A production layout guard,
all-slot Swift tests, full Swift suite and both release app builds pass. This
is app source only; live HHL comparison, input behavior and wake regression
remain physical gates. See [qualification](../qualification/native-switch-digital-editor.md).

Latest E07 motion editor: both native views now guard the HHL IMU block's six
per-axis gyro and accelerometer sensitivity bytes through the existing
private-backup/verified-restore flow. The production layout guard, two focused
tests, full Swift suite and both app release builds pass. Calibration and
firmware were untouched; live motion and HHL compatibility remain physical
gates. See [qualification](../qualification/native-imu-sensitivity-editor.md).

Latest E12 report qualification: the Switch adapter now keeps signed mapper
stick values until after its 12-bit clamp, preventing an invalid negative
value from wrapping to the positive edge. The production `0x30` packet test
covers every ordinary button and stick extremes; all eight ASan/UBSan report
mode cases and a flag-off GCU-R4K target build pass. Normal mapped input
behavior and the installed pair are unchanged. See [report tests](report-serializer-tests.md).

The Wii production adapter and vendor
encoder pass deterministic Sideways motion `0x31`, IR-enable `0x33` and
stick-driven pointer movement tests under
ASan/UBSan, alongside the other seven report-mode cases. Physical IMU/IR and
console acceptance remain unverified. See [report tests](report-serializer-tests.md).

The E12 N64 serializer now also passes neutral, nominal and saturated axis
cases under the same sanitizer suite. Physical stick calibration and N64 bus
timing remain unverified.

Latest E07 base RGB editor: both native apps now guard the existing HHL
animation, speed, brightness and idle-glow bytes through private backup and verified restore.
The production layout guard, focused/full Swift tests and both release bundles
pass. Firmware and device settings were untouched; physical HHL comparison,
LED current and persistence remain open. See [qualification](../qualification/native-base-rgb-editor.md).

| ID | Status | Work and evidence needed |
| --- | --- | --- |
| E01 | done | Pin installed source and verify exact installer/recovery hashes; see [baseline](baseline.md). |
| E02 | physical | Production Switch 2 wake radio code is separate from the SRAM diagnostic and passes host protocol/fault tests and target build; FLASH/RAM comparison is recorded in [wake refactor](wake-refactor.md). A final powered-standby board-hook check now rejects a changed HHL pair or manual host choice before radio activity; sanitizer-backed fault cases and two matching full opt-in UF2 builds pass. See [standby handoff](standby-host-handoff.md). Physical wake, reconnect and manufacturer regression are needed before replacement. |
| E03 | active | Versioned ID 5 storage, read-only metadata/capture status, optional queued `0xB2` owner controls, HHL forget preflight and deferred pairing capture pass production-handler virtual-flash and target-build tests. The official HHL app passes 21 browser-to-virtual-controller checks; see [selection design](host-selection.md). Bounded runtime paging is now opt-in source code; whole-HAL and physical HHL/multi-host behavior still need qualification. |
| E04 | active | Deterministic attempt planning, exact-bond HHL slot guard, manual Classic paging and bounded automatic startup sweep are source-implemented behind separate flags. FLOSS cancellation simulation, its 11 non-performance suites and the combined RP2040 target build pass. A connected host is the sole link-loss grace target. Native-standby wake now fails closed when the selected or last connected host and bond differ from the single enrolled Switch 2 legacy pair. Automatic selection also honors an exact confirmed host wake preference, including disabled wake or Switch 1; both powered-standby and battery power-on hooks use the same policy, and the standby hook rechecks the pair before radio activity. Pure sanitizer cases, standby and power-on fault tests, and matching target builds for both wake variants pass. See [automatic wake preference](auto-wake-selection.md). A separate opt-in exact-bond profile handoff passed pure matcher, stateful virtual task/flash, two-thread queue stress, final target and 21 official-app virtual checks; clean automatic switches made zero flash writes while unsaved edits were retained. Native apps offer address-guarded manual selection, two header and selected-row readbacks, a fresh host-list reload, owner console classification and guarded wake preference. They cannot edit pairing keys. Extracted production HAL host-routing and GAP/HID callback bodies already have deterministic source tests; the host-route suite passed again on 2026-12-30. Complete bridge/radio scheduling, physical multi-host trials and secondary-host wake remain. |
| E05 | active | Optional versioned RGB record and background renderer pass host tests and RP2040 target build; pairing, firmware-update and exact-bond confirmed-console events reach the RGB task through atomic flags without LED work in those paths. A cross-core active-rule publication race was corrected; the renderer now takes one consistent rule snapshot per frame. A 20,000-save ThreadSanitizer stress test and reproducible combined target builds pass. ESP32 transport faults produce a bounded three-second indication during radio restart. A queued `0xB4` rule read/edit command passed sanitizers, virtual flash/torn-write cases and 21 official HHL app checks with the extension enabled. Native apps offer guarded add, color, condition/profile and priority replacement, and indexed deletion after private export and two readbacks; the Mac helper covers compare and explicit restore. See [RGB rules](rgb-rules.md). Physical fault/LED behavior, profile-change timing and app/power qualification remain. Ship-mode standby has no powered RGB output. |
| E06 | active | Offline unified installer uses exact pair/kit verification, fresh private backup, both ROM routes, per-processor consent, readback and stop-on-failure sequence. The manifest now requires optional-record declarations for every future pair and permits omission only for the exact two pinned legacy image sets. Future pairs with RGB/turbo/sequence records require twice-read private checked backups and a second comparison after ROM preflight before any write. A rejected `sequence-v1` plan was corrected. A future pair declaring private `hosts-v1` is blocked at the plan and runner until host-database backup/restore is qualified. A private record-pool inspector, ROM-only double-read 64 KiB top-flash backup tool now integrated into the prewrite BOOTSEL preflight, write-free sector planner, source-only restore state machine, pinned picotool backend and guarded restore entry point pass focused tests, including interrupted-sector resume with fresh consent. A separate optional binder checks a private backup against live ROM top area before and after a volatile-RAM flash-ID probe, stores an owner-only receipt, and makes the experimental restore reject mismatched flash IDs before consent or sector writes. Older backups remain on the manual path. Before a consented write, the backend unmounts BOOTSEL mass storage and checks for a remount before every command; no-op restoration leaves it mounted. The Apple Silicon picotool with USB support is built and checked in a separate owner-local folder. Exact packaged offline checks pass; physical RAM probe, ROM reads, OS-level exclusive access and complete private recovery still need qualification. See [installer qualification](release-preflight.md). Physical adapter execution and complete restoration remain unverified; current route needs hidden buttons and is not closed-shell. |
| E07 | active | Shared Swift codec and CoreBluetooth/Keychain client; Mac and unsigned iPhone app bundles build. The client reads profiles, host metadata, pair-capture status, configuration-link timing, updater battery status, both firmware versions, optional turbo settings and RGB rules. Active HHL blocks now require two matching reads before export in a device-MAC/firmware-pair-bound `.hjb2` private archive. A guarded source-only restore reuses manufacturer writes, checks each changed block before saving, requires the save acknowledgement and verifies all nine blocks twice; production-handler virtual flash passes success, interruption and failed-save cases. It is not a full controller recovery backup. An opt-in `0xB6` command now exposes all four durable profile records without switching; the native apps twice verify and export a private `.hjpf` archive. A separate off-by-default `0xB7` path stages one inactive-profile restore in SRAM and verifies durable readback twice. Source, virtual flash and combined target builds pass, while physical BLE, full recovery and profile restoration remain open. See [saved-profile snapshot](native-profile-snapshot.md) and [inactive-profile restore](native-profile-restore.md). Profile metadata reads publish only a consistent four-record snapshot; a guarded manual switch reuses the manufacturer's `0x07` command and requires its success acknowledgement plus two complete matching readbacks. Optional turbo, full eight-step face-sequence and RGB add/color/condition-profile/priority/delete editing require saved backups, explicit confirmation, acknowledgements and two readbacks. Host slot selection requires owner confirmation and two header readbacks. Owner console classification uses a guarded slot-address command and two full row readbacks; the native UI offers disabled or Switch 2 wake for an explicitly identified Switch 2 host, while clearing classification preserves the bond and Switch 1 wake remains unavailable. A wake preference edit for the same confirmed type now retains stronger USB/protocol evidence instead of downgrading it to owner-only, with C and Swift tests plus matching target builds. Pairing secrets are never shown. Direct manufacturer editing and firmware writes remain disabled in the apps. The Mac-only plan tab now invokes the verified standalone installer without its execution flag; its bounded runner preserves the final result after noisy checksum checks. Exact owner-local package plan and 51 Swift tests pass (one owner-local test skips without its path). See [native configuration](native-config.md), [Mac installer plan](native-installer-plan.md), [settings restore](native-settings-restore.md) and [host selection](host-selection.md). Sign/install iPhone app, qualify physical BLE backup/restore, add remaining guarded editors and complete physical USB installer integration. |
| E08 | active | A disabled-by-default bounded face turbo engine, versioned ID 9 per-profile record, mapper hook and atomic cross-core publication pass sanitizer/fault tests and target build; profile index 0 is always automation-free. A queued `0xB3` configuration command and guarded native app edit transaction are source-qualified. The opt-in face-sequence engine now has canonical ID 10 per-profile storage, guarded `0xB5` read/queued write, manufacturer-chord suppression, cached report settings and private `.gcsq` backup/restore. ASan/UBSan, ThreadSanitizer, virtual flash/torn-write and 21 official HHL app virtual checks pass with RGB/turbo/sequence compiled. The future-pair installer backs up `sequence-v1` when explicitly declared; the installed pair declares none. A report-mode audit restricts optional automation to six compatible layouts and suppresses it during manufacturer chords. The production allow policy and both engines pass a sanitizer-backed all-format test; SNES, GameCube, Slippi and XInput production report serializers plus Switch and SInput vendor HID packet encoders pass six sanitizer-backed cases; N64 and Wii `0x30`/`0x32` production reports confirm ordinary controls with automation disabled. The eight-case sanitizer suite passes, and two isolated target builds match. See [turbo](turbo.md), [sequences](face-sequences.md), [mode audit](face-mode-audit.md) and [report tests](report-serializer-tests.md). The guarded native editor and exact owner-local recovery package passed offline checks; all documented Wii report layouts and profile transitions have production-source host tests; physical editor, controller input and radio timing validation remain before release. |
| E09 | active | The exact pre-turbo and final turbo-enabled compiled button-scan routines returned identical bytes and 210 modeled cycles for 4,096 patterns (min/median/p95/p99/max). Optional turbo edge scheduling avoids division on most held-button reports. Whole mapper, USB and Bluetooth latency/jitter and physical stock comparison remain unmeasured; optimize only measured bottlenecks. |
| E10 | active | Isolated Switch 1 packet preparation/tests and SRAM-only Classic HCI feature probe compile. The probe strictly decodes standard truncated-page, broadcast and synchronization-train command bits and queries feature page 2. Its SRAM launcher now accepts the protected 1798360006 / 0xB005 pair under a tested exact-version gate; the current SRAM image was rebuilt and hashed but not loaded on the controller. See [research](switch1-wake-research.md). The pinned 0xB005 bridge source was rechecked: it exposes VHCI, hello, radio start and battery monitoring, but not the direct controller clock/descriptor/ROM handoff operations used by a public demonstration. A pinned read-only ROM CSB code fingerprint utility now passes offline tests and verifies the exact owner recovery kit, but requires physically exposed ESP32 ROM serial access. An isolated ESP-IDF 5.5.7 hybrid-stack link experiment shows Bluedroid-capable bridge compilation with a forced host lifecycle and 14% app-partition headroom; it proves neither runtime host handoff nor wake and is reproduced by a non-flashing script. See [hybrid stack](switch1-hybrid-stack.md). A separate [controller-only design](switch1-controller-only.md) isolates a bounded, exact-bond wake admission and fail-closed bridge handoff policy that passed ASan/UBSan host tests. The policy now tracks repeated RF responses and a 634-microsecond Phase 3 deadline; an isolated ESP32 target compiles it with 603,040 bytes of app-partition headroom, but still has no RF backend. A [ROM boundary audit](switch1-rom-boundary.md) confirms named CSB, clock and ACL entry points in the pinned ESP-IDF linker map while isolating unpublished descriptor/function-table layouts and RF timing as the missing evidence. The controller-only backend and isolated bridge protocol remain unimplemented. RF acceptance requires physical tests. |
| E11 | physical | Repeat installed Switch 2 wake trials, actual power/current measurement, multi-console tests and HHL app regression on hardware. No persistent write without separate approval. |
| E12 | active | Unified release/recovery qualification, reproducible images, exact package tests and source review before asking for any deployment. A source-level XInput output bounds defect was fixed in the library and passed an exact-length ASan/UBSan production-callback test plus the combined GCU-R4K target build; see [XInput output bounds](xinput-output-bounds.md). Complete report-mode, physical and package regressions remain. |
| E13 | active | Qualify a separate encrypted, owner-authenticated BLE path for optional host/profile controls and any future wireless update. The HHL-compatible token path is unencrypted. FLOSS supports LE Secure Connections, passkey input, authenticated GATT permissions and security-level checks, but its SMP configuration is global and the SInput BLE mode changes it for gameplay. A vendor path must isolate configuration mode, preserve HHL and Switch 2 radio behavior, survive reconnect/replay/failure tests, and then pass physical Mac/iPhone interoperability before sensitive wireless writes are release-ready. See [BLE security boundary](ble-config-security.md). |
| E14 | physical | **Change Grip/Order disconnect regression.** On the installed pair, opening the Switch 2's Change Grip/Order menu disconnects controllers, but the GCU promptly pages its saved host and claims player 1 again. The desired behavior is LED fade and battery shutdown. The opt-in, default-off source candidate handles modeled direct remote ACL `0x13`/`0x15` and a peer-first HID-channel close followed by local ACL `0x16` on the same handle, and an explicit host HID virtual-cable-unplug. It retains reconnect after local teardown, stale-handle closure or timeout. Twenty-seven compiled-target cases pass with 18 flag-off controls; the pinned FLOSS simulator covers both channel-first and virtual-unplug paths. The separate default-off RAM trace and read-only USB client build and pass offline tests. Neither option has been installed or physically qualified. The menu's actual event is unknown; ship-mode power loss may erase the trace before USB retrieval. Capture menu/sleep/transient events with a separately authorized diagnostic image or external link analysis before qualifying the fix. See [E14 qualification](../qualification/change-grip-order.md). |

E13 transport qualification: the pinned FLOSS stack can carry the 54-byte
face-sequence SET frame after an ATT MTU of at least 57 is negotiated. A
new simulator found and an opt-in patch corrected acceptance of writes and
client notifications larger than a link's negotiated MTU. Four transport
cases, 11 FLOSS suites, the
production callback sanitizer test and a combined RP2040 target build pass.
Real Apple/ESP32 MTU negotiation is still unverified. See
[ATT transport qualification](../qualification/floss-att-mtu.md).

E06 recovery identity prerequisite: the source-only BOOTSEL backend can now
query the RP2040's external flash ID with pinned `picotool info -d`, reject
missing/ambiguous IDs and recheck the USB ROM address afterward. This runs a
volatile SRAM helper, not a pure immutable-ROM read. Fifteen backend and 89
release-preflight tests pass. The owner controller has not been probed, and a
private backup receipt is not yet bound to this ID; `hosts-v1` stays blocked.
See [release preflight](release-preflight.md).

E14 combined integration: both mutually exclusive wake variants compile with
host selection, RGB, automation, secure BLE and the default-off grip option;
19 compiled-target callback cases pass in each variant. This is modeled
qualification only. The real Change Grip/Order signal and shutdown remain
unverified, and no image was installed.

Current E13/GCU-07 source status: the default-off authenticated service now
admits only optional B3 turbo, B4 RGB and B5 face-sequence settings packets
after a durable level-4 bond and fresh nonce. Its one-slot task dispatch and
session-bound reply handle immediate and deferred results; timeout fences
further writes and requires readback because the save outcome may be unknown.
The compiled production GATT and WebUSB fixtures pass ASan/UBSan, WebUSB
passes ThreadSanitizer, default and combined RP2040 targets build, and the
official HHL app passes 21 production-handler virtual operations. The debug
Mac/iPhone app reads the authenticated firmware pair and can optionally read
the full ordered RGB rule set, low-battery threshold, turbo profiles and
face-sequence profiles twice, then export local `.gcrb`, `.gctb` and `.gcsq`
backups. A bounded Apple ATT retry test
passes. The normal optional editors still use the
legacy app channel and cannot yet use this secure route. Live Apple pairing,
transport handoff and Switch coexistence are not qualified; do not deploy a
secure-service image or represent these optional wireless edits as complete.
See [service candidate](secure-ble-service.md) and [ownership report](../qualification/webusb-source-ownership.md).

The main blockers are unverified Switch 1 radio behavior on the installed ESP32 revision; no physical timing/current baseline; and no safe way to declare multi-console wake until a host identity is confirmed. These do not block storage, UI, RGB, update and test development.

E13 offline progress: an isolated, unlinked six-digit controller-button passkey input component and sanitizer-backed boundary test are ready. It is a prerequisite experiment for a distinct FLOSS authenticated configuration mode, not an enabled BLE service or a release feature. See [passkey experiment](secure-ble-passkey.md).

Latest E13 opt-in integration: a separate explicitly activated GATT service now has a durable level-4 bond gate, HCI nonce, sequenced PING, cached read-only power STATUS and indexed read-only manufacturer configuration blocks. A single reply stays available across ATT fragments until a level-4, sequenced ACK names it. The debug native probe validates one full block and keeps no private copy after completion. The source callback rejects a second LE central and retries a refused HCI disconnect at a bounded rate until the extra slot clears. A global SMP policy change closes the secure mode without overwriting its newer owner; the sanitizer harness injects that change. Production callback sanitizer, pinned FLOSS simulator, opt-in target, full Swift suite and Mac/iPhone build checks pass. Settings writes remain disabled; live Apple pairing, radio coexistence and policy ordering need physical qualification. See [service candidate](secure-ble-service.md).

Latest E13 command prerequisite: an isolated versioned frame binds each privileged command to a fresh caller-supplied session nonce and a monotonic sequence, and refuses stale/malformed writes without refreshing activity. Passkey, session and command-frame host tests pass under ASan/UBSan. It is not linked to firmware; controller entropy, authenticated GATT registration, SMP integration, app exchange and physical compatibility remain open. See [secure-mode experiment](secure-ble-passkey.md).

An isolated HCI `LE_Rand` requester now supplies a possible controller-side nonce without relying on RP2040 software PRNG assumptions. It rejects malformed and late completions under sanitizer-backed host fault tests. Two pinned FLOSS simulator cases pass for the real HCI callback and an unauthenticated GATT write rejection. Actual ESP32 command support and the authenticated service are still unverified and uninstalled.

The four E13 C components have been consolidated into the RP2040 library and compile in a default target build; the same source passes the host tests. No production code calls them yet, and no firmware was installed. See [secure-mode qualification](secure-ble-passkey.md).

An opt-in, hash-pinned third FLOSS patch now snapshots the effective SMP configuration so a distinct secure mode can restore its prior policy. The simulator snapshot/restore case, eleven FLOSS suites and a source-only RP2040 target build pass. A policy ownership gate, actual service and Apple interoperability remain open; see [patch qualification](../../patches/floss/README.md).

An experimental, default-off [authenticated BLE enrollment candidate](secure-ble-service.md) now registers a second GATT service and accepts only a nonce read and sequenced PING after an explicit three-button hold. Its production callbacks pass ASan/UBSan virtual tests, and a patched RP2040 target builds. Sensitive settings writes are deliberately rejected; app exchange, live Apple pairing and coexistence remain open. No image was installed.

Latest E13 durability prerequisite: a second opt-in patch for the pinned FLOSS LE SMP cache checks durable flash readback before reporting a saved bond, quarantines failed slots for the current boot and preserves existing peers when all LE slots are full. The unmodified stack fails the injected-write test; the patched source passes ASan/UBSan, eleven FLOSS suites and an integrated RP2040 target build. The secure GATT service and native client remain open; this patch is not installed. See [patch qualification](../../patches/floss/README.md).

Latest E04 source qualification: an opt-in generation-checked profile handoff now holds the first Bluetooth HID report until the confirmed host's HHL profile is applied, cancels cleanly on disconnect, and permits ordinary input with automated face input suppressed after a terminal storage failure. Fourteen production-task virtual profile cases passed ASan/UBSan and ThreadSanitizer, six production automation runtime cases passed ASan/UBSan, the official HHL app passed 21 virtual checks, and two integrated UF2 builds matched. Physical first-report latency and cross-host profile behavior remain open; the protected installed firmware was not changed. See [first-report handoff](host-selection.md#first-report-profile-handoff).

The E04 scheduler call-site audit confirmed core 1 registration through `.fn = profiles_task` and measured 1,000 modeled queue-to-task delays: median 16.236 ms, p99 28.249 ms. The fixture includes the production scheduler and task intervals but modeled work durations. A live time-to-first-report benchmark remains necessary before changing the 16 ms interval or claiming a performance gain.

Latest E05 performance qualification: the RGB renderer avoids revalidating an already validated snapshot for every group, while public rule input remains validated. A 12-rule, 32-group Mac fixture measured median selection work of 680 ns before the renderer path change and 310 ns afterward; RGB sanitizer, ThreadSanitizer and virtual persistence tests pass, and two integrated target builds match. This is a CPU work reduction, not a physical input-latency or current result. The standby match bit has no live producer in either ship mode or powered standby and remains unavailable in the native app pending a low-current hardware design; see [RGB rules](rgb-rules.md).

Latest E06/E07 installer handoff: a checksummed offline `GuidedUpdate.command` now selects named pairs, runs the existing installer read-only first, and requires typed `UPDATE` plus the existing ROM and processor-specific confirmations before any flash write. The Mac app opens that standalone command only after a successful plan for the unchanged package and pair; it can also open the independent recovery menu. Five helper tests, 78 release-preflight tests, 54 Swift tests (one owner-local skip), a Mac release build, and the exact 31-file package's plan-only launch passed. The package still has no enhanced firmware pair, no physical ROM trial under this workflow, and no qualified `hosts-v1` restoration; the installation gate remains closed. See [Mac installer integration](native-installer-plan.md).

E04 mode-transition audit: `_bt_hal_session_closed` cancels a pending handoff but intentionally leaves an already applied host profile live for same-host reconnect grace. A later Bluetooth connection queues the durable manual profile before selecting its own. The production Auto state machine settles after a successful wireless connection; its task returns before examining a newly attached USB host. The app's USB mode command requires an existing USB transport. A normal wireless-to-wired change therefore requires reboot, and the virtual power-cycle test confirms that reboot reloads the durable manual HHL profile. The 15-case production-task virtual suite now also confirms that disconnect releases the report gate while retaining the live profile, and a subsequent manual selection restores the durable profile without a flash write; ASan/UBSan and ThreadSanitizer both pass. A disconnected same-boot BLE configuration session may still edit the last active profile, which the official app identifies by its active index. Preserve this behavior unless a concrete usability failure is reproduced; resetting on every disconnect would add profile reloads and possible writes to reconnect and shutdown paths. Whole-HAL mode transitions remain a broader test item, but this specific suspected wired-profile leak is not an established defect.

Latest E06 qualification: pinned picotool 2.3.1 CLI options were checked against the source-only ROM adapter. Bounded 90-second ROM commands and 15-second volume unmount now prevent an indefinite hung recovery step; timeout failure injection confirms no implicit retry or further authorized sector write. The `hosts-v1` installer gate remains closed until physical ROM backup/restore and exclusive USB access are qualified.

Latest E07 qualification: the native apps can import a private `.hjpf` archive for **read-only comparison** with the last twice-read saved-profile snapshot. The codec rejects a changed device MAC, firmware pair or archive checksum; the UI identifies changed profile numbers. An opt-in source-only restore can now update one inactive profile, but it is not physically qualified and does not replace the private ROM backup. Swift focused tests and both release app builds pass; live configuration-link behavior remains unverified.

Latest E07 BLE pairing reliability: the production six-button enrollment path now refuses to report a durable token or grant access after a token-store write failure. A production-source host fault harness and the shared Swift decoder/session test pass; the client prompts a retry using HHL's existing terminal pairing state. The underlying BLE configuration characteristic still permits unencrypted token exchange, so authenticated transport and live HHL coexistence remain open. See [BLE security boundary](ble-config-security.md).
The RP2040 FLOSS store's RAM mirror now rolls back failed writes and deletes, so a failed sector command cannot be mistaken for a saved record by a later store read in the same boot. A virtual-flash test exercises insertion, replacement, deletion and restart against the extracted production store. This does not guarantee durability after partial physical flash corruption or correct higher-level FLOSS bond-cache state; those remain qualification items.

Latest E03 qualification: host type confirmation now retains stronger evidence for the same type and rejects a conflicting owner-level reassignment until the classification is explicitly cleared. The direct store API, queued command and Swift app enforce this policy. C sanitizer, production-handler virtual and Swift tests pass; two opt-in target builds match. Secondary-host pairing, whole-HAL callbacks and physical console selection remain open.

Latest E04/E07 qualification: a guarded saved-host profile association now checks the slot address before the ID 5 write. The native apps expose the association with an acknowledgement and two matching row readbacks. Production-handler virtual flash, C sanitizers, Swift tests and reproducible target builds pass. The association remains optional source code; actual multi-console profile handoff and configuration BLE behavior are unverified on hardware.

Latest E07 profile-restore gate: the B7 transaction and native app restore are disabled in the installed firmware. The source-only guided installer now captures the whole 64 KiB private top area during BOOTSEL preflight, before any processor consent, but that exact packaged ROM read and full restoration are not physically qualified. Do not package or deploy a B7-enabled image until that independent recovery gap and a physical authenticated transport trial are closed. See [restore evidence](native-profile-restore.md).

Latest E06 packaging: the source packager now copies the pinned, hash-verified Apple Silicon picotool/libusb and licenses beside an explicitly named experimental top-area restore launcher and offline guide. The ordinary installer never calls it. Its entry point still requires a separate execution flag, GCU-R4K identity confirmation and exact changed-sector consent. ROM writes and full restoration remain physically unverified; the `hosts-v1` gate stays closed.

Latest E04 reconnect correction: `GCU_HOST_AUTO=ON` now latches the last host from the actual connected address and exact saved Classic bond on every Switch HID connection. An unknown or manually disallowed inbound host clears a stale page target and cannot redirect link-loss grace to another console. A configuration beacon alongside gameplay preserves the verified host. Sanitizer-backed matcher/concurrency cases and two matching combined target builds pass; real FLOSS callback order and physical multi-console reconnection remain open. See [host selection](host-selection.md).

Latest E03/E04 pairing protection: under the optional host-slot guard, a valid multi-host database prevents background pairing-complete and HID-connected callbacks for another Classic address from replacing HHL’s legacy Switch pair. Same-host renewal and explicit pairing mode remain available; absent/invalid optional storage keeps manufacturer behavior. ASan/UBSan pure policy tests and reproducible all-option/default-off target builds pass. Actual callbacks, manual selection and re-pairing remain physically unverified.

Latest E08 report coverage: the production Wii encoder now passes an ASan/UBSan harness for report IDs `0x30`–`0x37`, `0x3D` and alternating `0x3E`/`0x3F`; mode-specific lengths and Remote A preservation are checked where applicable. All eight serializer cases pass. Motion/IR field detail, Bluetooth timing and physical console acceptance remain open.

Latest E06 command hardening: ESP32 image substitution now fails closed unless the pinned recovery kit command has exactly the reviewed write flags and three offsets. Malformed-command fault cases and the 70-test release-preflight suite pass; the owner-local package and physical ROM/readback path still need requalification before use.

Latest E04/E07 priority control: an address-guarded `0xB2` write and Mac/iPhone editor can set each saved secondary host's automatic retry priority without changing HHL's first-attempt legacy slot. C concurrency/sanitizer tests, production virtual WebUSB/flash failure and reboot tests, five Swift host tests, both release app builds, 21 official HHL app virtual checks, two matching minimal target builds and one combined target build pass. Physical multi-host timing and authenticated BLE editing remain open.

Latest E12 transport reliability: the RP2040 HCI bridge previously disarmed its oldest-command timeout for any Command Complete or Command Status event. It now requires a complete event with the matching opcode; unrelated, short and malformed responses leave the watchdog armed. The source uses the same predicate in both FLOSS and BTstack transport builds. A host ASan/UBSan case and default and combined target builds pass; see [HCI response qualification](hci-command-response.md). The installed firmware pair is unchanged.

Latest E04 event-order evidence: the exact FLOSS simulator now exercises an inbound HID connection while a different absent host is being paged. Its callback reports the actual connected address, and the production `console_hosts_match_connected` function selects only that peer's exact saved key; a changed key is rejected. The event-order case passes. This tests FLOSS event delivery plus the production host matcher, not the whole GCU HAL callback or real radio. See [host selection](host-selection.md).

Latest E04 bond-load hardening: the pinned FLOSS add API can report success even when its own bond-record flash write fails. The GCU auto, manual and legacy Switch page paths now verify the exact key in FLOSS RAM before connecting. Two opt-in target builds match and the default target builds; physical persistence and injected FLOSS store-failure behavior remain open. See [host selection](host-selection.md).

Latest E04 manual-selection guard: the optional `0xB2` manual command now includes the expected saved host address and rejects a changed slot in the queued task. The native client checks two headers and two matching row addresses after the save acknowledgement. ASan/UBSan, ThreadSanitizer, stateful production virtual flash and 21 unchanged official HHL app checks pass; two matching opt-in target UF2 builds and both Apple release builds pass. The installed pair is unchanged. Physical BLE/manual host selection and complete private host-record restoration remain open; see [host selection](host-selection.md).

Latest E07 security audit: the reused manufacturer BLE configuration write characteristic has no encryption permission and authenticates with a reusable 16-byte token. The six-button code controls initial enrollment, but a token observed on an unencrypted session can be replayed; optional vendor writes are not yet a transport-secure channel. FLOSS supports SMP and encrypted GATT permissions, but HHL compatibility and authenticated pairing behavior need an isolated implementation and physical test. Keep wireless firmware updates disabled; see [BLE security boundary](ble-config-security.md).

Latest E13 secure-mode policy: a separately compiled experimental session module pins one connection handle, requires level-4 LE Secure Connections on every privileged write, times out after two minutes, and revokes on disconnect, downgrade, clock rollback or gameplay/config conflict. Passkey entry and policy pass ASan/UBSan host tests. Neither module is linked to production. A distinct authenticated GATT service, explicit activation, SMP policy ownership, native app support and physical Apple interoperability remain open; see [passkey experiment](secure-ble-passkey.md).

Latest E12 pairing-store fault handling: after a failed sector operation the production FLOSS store reloads the actual XIP image; a damaged current-format checksum fails closed for the session. Virtual flash now exercises partial programming and complete programming with a late error. The source-only wake-option target builds. This does not repair an interrupted physical write or establish radio bond-cache persistence; see [BLE store qualification](ble-config-security.md).

Latest E12 capacity and cache review: the unchanged sixteen-slot FLOSS store returns `NOMEM` without eviction at capacity in the production-source virtual-flash test. Four Classic bonds, four LE bonds and their CCCDs plus the current singleton records can fill every slot. The pinned FLOSS Classic and SMP bond caches can report a new bond after their HAL write fails; a separate submodule fix and injected failure test remain. See [BLE store qualification](ble-config-security.md).

Latest E12 Classic cache remediation: an isolated patch against pinned FLOSS `02cd2e3` verifies the durable Classic record, restores the actual old/new slot after a failed write and returns a failure from `floss_gap_bond_add` when the bond did not persist. A deterministic failure was reproduced before the patch; the focused cases and all eleven nonperformance FLOSS suites pass after it. A separate opt-in LE SMP cache patch and a Classic delete-verification patch have since passed isolated fault cases and target builds. All patches remain off by default; physical power-loss behavior and deployment integration remain open. See [patches/floss](../../patches/floss/README.md) and [Classic delete qualification](../qualification/floss-classic-delete.md).

Latest E10 initialized-state probe: an isolated ESP32 bridge variant reads the chip revision, BT controller enable state, idle CSB environment pointers and plausibility of the linked function-table pointer without transmitting or modifying controller state. Its linker gate distinguishes ROM CSB cells from the controller archive's BSS override of `r_ip_funcs_p`. Target compilation passed; the diagnostic was not flashed or run, and it cannot establish descriptor layout or RF wake timing. See [ROM boundary](switch1-rom-boundary.md).

Latest E10 provenance and runtime boundary: the non-flashing bridge builder now requires exact clean ESP-IDF and HOJA library inputs and records staged original probe/policy source hashes. Three input-gate tests and a fresh 445,664-byte controller-probe link passed; the output remains path-dependent and uninstalled. The pinned `0xB005` bridge's two-second RP2040 quiet watchdog is an additional requirement for any mutually exclusive wake backend. The missing raw RF timing and safe VHCI handoff still require physical evidence; see [controller-only path](switch1-controller-only.md).

Latest E05 native editor: priority can be changed through the existing private-backup, explicit-confirmation, acknowledgement and two-readback transaction. A source-only 5–50% low-battery RGB threshold now has a v2 record, queued transport, matching private backup, installer declaration and guarded native transaction. Two matching target builds, C/Python tests, 54 Swift tests and both release app builds pass. An exact 29-file owner-local offline package passes checksum and synthetic RGB-backup verification; a packager repair allows identical repeated builds despite read-only utility files. The package contains no new deployment image. Physical lighting/current/input and live BLE edit checks remain; battery-protection limits are unchanged. See [RGB rules](rgb-rules.md) and [package evidence](rgb-threshold-package.md).

Latest E09 report freshness: a shared FLOSS packet pool can report `BUSY` after `can_send_now` passes. The GCU previously counted that report as sent. The callback now marks success only after `FLOSS_OK` and retries a **fresh** report on the existing task poll after `BUSY`; the Wii last-report timestamp also reflects actual delivery. Four FLOSS simulator cases pass, including forced pool exhaustion, and the combined target build is recorded in [report retry qualification](report-busy-retry.md). Physical latency and report-loss rates remain open.

Latest E05/E07 native RGB editing: the apps now add, replace a selected rule's color while preserving its other fields, and delete a selected rule using the firmware's existing `0xB4` operations. The final-rule deletion path now accepts an empty twice-read result and emits a new checked backup. Four focused RGB tests, the full 53-test Swift suite (one owner-local kit test skipped) and both Apple app builds pass. Firmware, HHL blocks and the installed pair are unchanged; live BLE, concurrent clients and physical LED behavior remain open. See [RGB rules](rgb-rules.md).

Latest E07 secure readback: the debug Mac/iPhone probe can optionally collect RGB, turbo and face-sequence records over the separate authenticated service. It compares two complete reads and prepares private checked backups tied to the same authenticated firmware pair. The face-sequence addition passed 69 Core tests (one owner-local skip), one Apple test and both release app builds. The installed pair has no secure service; live BLE, file export and manufacturer coexistence remain physical checks after separate installation authorization. See [face-sequence secure readback](../qualification/secure-face-read.md).

Latest E13/GCU-07 transport ownership: an atomic generation claim now prevents a conditional WebUSB sink close or secure enrollment from replacing a newer claimant. Two concurrent-claim campaigns, the secure GATT interloper case, production sanitizer tests, 21 official HHL app operations and default/combined target builds pass. This source-only change does not establish in-flight send safety, pointer-only legacy session ownership or physical radio coexistence. See [atomic claim qualification](../qualification/webusb-atomic-claim.md).

Earlier E13 host-read increment: the opt-in secure service admitted only the existing version-1 `0xB1` host metadata read, including its 17-byte response, through the authenticated result/ACK route. The later guarded `0xB2` source gate is recorded below. The production GATT sanitizer test, full Swift suite and an opt-in RP2040 target build passed. The native app still uses the legacy token channel for host management, so its address metadata is not yet protected by this new route. Physical BLE interoperability and Switch 2 regression remain open. See [host-read qualification](../qualification/secure-host-metadata.md).

The debug Mac/iPhone diagnostic can now request that secure host list twice and expose the verified count; its stateful reader rejects changed headers or rows, unavailable storage and incomplete passes. The ordinary app host editor still uses the legacy token channel. Eighty-three Swift core tests (one owner-local skip), two Apple tests and both release product builds pass. Physical CoreBluetooth behavior remains open.

E13 host-control source gate: the authenticated service now admits only address-guarded `0xB2` slot edits and automatic selection, leaving the old unguarded experimental forms on USB only. A production GATT callback sanitizer fixture checks admission, sequence preservation on refusal and guarded response/ACK delivery; the Swift codec checks the same wire boundary, and the opt-in target links. This is protocol preparation, not a finished native-app editing workflow or physical security qualification. See [secure host control](../qualification/secure-host-control.md).

E06 private-host recovery increment: a source-level virtual ROM trial now
interrupts restoration of a synthetic two-host record, then requires a new
consent and confirms exact top-area recovery and valid host selection. This
adds host-specific fault coverage but does not open the `hosts-v1` installer
gate: physical RAM probe, ROM write and packaged restore remain unverified.

E04/E07 secure host-selection increment: a debug-only Mac/iPhone selector now
compares a fresh, twice-read full host list and firmware pair with the
owner-reviewed snapshot before one guarded edit. It requires the existing
saved-record ACK and two header/selected-row readbacks; a lost link after the
write has an unknown result and is never retried automatically. Core and
Apple tests, both app product builds and 21 official HHL app operations against
the production-handler virtual controller pass. Physical authenticated BLE,
multi-host save/reconnect and HHL coexistence remain open. See [host-selection
qualification](../qualification/secure-host-selection.md).

E07/E08 native settings increment: the Mac/iPhone apps now edit the four HHL
joystick deadzone fields through the existing guarded active-settings restore.
Untouched raw values and all calibration bytes are preserved; unsupported
analog layouts fail closed. The C layout assertion, 86 Swift core tests (one
owner-local skip), two Apple tests, a production-handler virtual-flash
save/reboot test and both release product builds pass. The
ordinary manufacturer path is unchanged. Physical edit, calibration and HHL
round-trip acceptance remain open; see [deadzone qualification](../qualification/native-deadzone-editor.md).

Latest E13/GCU-07 legacy close follow-up: ordinary BLE configuration and dongle stop now release only the exact sink session they captured, so a late close cannot drop a new link that reuses the same static sink pointer. The production BLE fixture passed the reused-pointer case under ASan/UBSan, generic WebUSB concurrency passed ASan/UBSan and ThreadSanitizer, and both protected and combined target builds passed. In-flight sends and physical radio coexistence remain open; no firmware was installed. See [atomic claim qualification](../qualification/webusb-atomic-claim.md).

E07/E08 native analog continuation: the Mac/iPhone apps now edit the two HHL
joystick response curves through the same backed-up, guarded active-settings
restore. Unknown analog layouts fail closed, and an untouched unset curve byte
is preserved exactly. The production C layout assertions, 88 Swift Core tests
(one owner-local skip), two Apple tests, seven production-handler virtual-flash
tests and both release app bundles pass. Physical BLE edit and HHL round trip
remain open; no controller firmware changed. See [curve qualification](../qualification/native-curve-editor.md).

E07/E08 native deadzone precision follow-up: the existing editor now uses the
manufacturer's 0.1% step and preserves an untouched raw field between steps.
It remains an app-only, physically unverified settings workflow; see
[deadzone qualification](../qualification/native-deadzone-editor.md).

E07/E08 native profile management continuation: selected-profile rename now
uses the manufacturer command with exported private settings/profile backups,
two complete INFO preflight passes, an exact deferred acknowledgement and two
matching final lists with the active slot unchanged. The production-handler
virtual-flash save/reboot case, 92 Core tests (one owner-local skip), two Apple tests and both app bundles
pass. The installed firmware cannot expose the required saved-profile backup;
live BLE and HHL round trip remain open. See [rename qualification](../qualification/native-profile-rename.md).

Latest E13/GCU-07 send follow-up: ordinary BLE and dongle bulk-reply callbacks now recheck the captured session at the final send site. The extracted production dongle test forces a same-pointer reconnect during its bounded poll wait and rejects the old reply; the production BLE fixture also rejects a stale same-pointer reply. Source sanitizers and protected/combined target builds pass. A packet already accepted by a radio queue cannot be revoked, and physical link/coexistence behavior is unverified. See [transport qualification](../qualification/webusb-atomic-claim.md).

Latest E07/GCU-07 private-read continuation: the debug native probe can now optionally collect all nine manufacturer settings blocks twice over the authenticated service and export the existing device-bound private `.hjb2` archive. The 240-slice Swift codec and compiled production GATT callback fixtures, mismatch/failure cases, full Swift suite and both release app builds pass. The installed pair has no secure service; no physical BLE, file export or HHL coexistence qualification is claimed. See [full-settings read qualification](../qualification/secure-settings-read.md).

Latest E07/GCU-07 authenticated edit continuation: a debug-only Mac/iPhone one-shot turbo editor now requires exported private device-bound settings and turbo backups, fresh twice-read equality, explicit confirmation, an authenticated SET acknowledgement and two matching target readbacks. The core transaction, production GATT reply route, full Swift suite and both app bundles pass offline. Link loss after SET is treated as an uncertain outcome without retry. This does not qualify live CoreBluetooth pairing, actual flash persistence or manufacturer coexistence, and no firmware was installed. See [secure turbo edit qualification](../qualification/secure-turbo-edit.md).

Latest E07/GCU-07 face edit continuation: the debug native view now offers one
similarly guarded face-sequence SET after fresh complete settings and face
reads match exported private backups. It verifies the authenticated result,
all four profiles twice and unchanged unrelated profiles; both optional write
paths check the negotiated ATT limit before dispatch. The production B5 GATT
callback fixture, 78 Swift Core tests (one owner-local skip) and two Apple
tests pass offline. Physical BLE and manufacturer coexistence remain open;
the protected firmware was not installed or changed. See [face qualification](../qualification/secure-face-read.md).

Latest E06 recovery bookkeeping: each fresh private ROM top-area backup now
has an owner-only checksum sidecar. The installer verifies it immediately
before processor consent, and the experimental restore launcher can consume
it without a copied command log. The 85-test release-preflight suite passes;
device binding, physical ROM restoration and `hosts-v1` installation remain
closed. See [recovery guide](private-top-restoration.md).

Latest E07/GCU-08 rename guard: the native apps reject a saved-profile backup
whose four record names no longer match the current manufacturer INFO list,
even if device and firmware identity match. The full Swift suite (93 Core,
one owner-local skip; two Apple) and both release app builds pass. This guards
against stale names, not unseen settings edits; no firmware was installed.
See [rename qualification](../qualification/native-profile-rename.md).

Latest E09 report freshness stress: the extracted production Bluetooth send
callback passed 8,192 deterministic congestion ticks under ASan/UBSan, with
current input on successful sends and no false delivery on `BUSY`. This is not
a physical input-to-console latency result. See [report qualification](report-busy-retry.md).

Latest E09 USB report freshness: protected-source and current production SOF
and transport callbacks are byte-identical. A new ASan/UBSan callback fixture
covers readiness delays, unfinished input work, a rejected HID send, fresh
retry, configuration-stream coexistence and 8,192 deterministic fault ticks.
The modeled 8/8/9 schedule delivered 720 reports in 6,000 SOFs; the fault
fixture's delivered-report gap min/median/p95/p99/max was 1/1/3/4/5 ms for
both source versions. This establishes no physical latency gain and justifies
no polling change. See [USB qualification](../qualification/usb-report-freshness.md).

Latest E09/E12 scheduler signal race: a deterministic production-scheduler
test reproduces a lost report signal when another interrupt arrives during
cycle reset. Both report and frame flags now use an atomic claim, with a byte
load on the no-event path. The old source loses the injected report signal;
the corrected source preserves it under ASan/UBSan. A default RP2040 target
build and two identical fixed-timestamp UF2 builds pass. This is a source-only
freshness correction, not a measured latency gain or installed firmware.
See [scheduler qualification](../qualification/task-signal-claim.md).

Latest E07/GCU-08 native haptics: the existing backup-bound settings restore
now has a guarded editor for the manufacturer's strength and trigger-rumble
bytes. It preserves reserved and unrelated bytes, rejects unknown layouts,
and requires save acknowledgement plus two full readbacks. Two focused and
the full Swift suite pass; Mac and unsigned iPhone release bundles build.
Physical BLE/HHL round trips and applied haptic behavior remain open. See
[haptic qualification](../qualification/native-haptic-edit.md).

Latest E07/GCU-08 saved-profile copy: the native apps now expose HHL's COPY
only between two inactive profiles, after exported private backups and two
fresh raw reads of each record. The exact deferred ACK and two complete
destination readbacks must match; other configuration actions are refused
during the transaction. Seven production virtual-profile tests, 95 Swift
Core tests (one owner-local skip), two Apple tests and both release app builds
pass. The installed firmware lacks the opt-in snapshot command, so this
source-only workflow is unavailable there and has no physical qualification.
See [copy qualification](../qualification/native-profile-copy.md).

Latest E07/E13 authenticated RGB threshold continuation: the debug native
view now offers one B4 low-battery threshold SET after fresh authenticated
settings and RGB snapshots match exported private backups. It requires an
exact sequenced result, ACK and two complete RGB readbacks with unchanged
rules. The 96-test Swift Core suite (one owner-local skip), two Apple tests,
production GATT callback sanitizer fixture and both release app builds pass.
The installed firmware lacks the service; live radio and HHL coexistence are
unverified. See [threshold qualification](../qualification/secure-rgb-threshold-edit.md).

Latest E07/E13 secure profile route: the opt-in authenticated GATT service now
admits existing B6 saved-profile reads and B7 guarded inactive-profile restore
frames with exact version, profile, length and token checks. Production GATT
sanitizers, 14 profile virtual-flash tests and two identical target builds pass.
The normal native profile editor still uses the HHL-compatible token service;
secure restore client migration, physical LE pairing, persistence and HHL coexistence
remain open. See [route qualification](../qualification/secure-profile-route.md).

Latest E07 secure saved-profile read: the debug Mac/iPhone secure view now
requests B6 after a fresh authenticated identity and twice-verified nine-block
settings read, assembles all four saved records twice, and offers a private
device-bound `.hjpf` export only on success. The shared codec matches the
firmware's B6/B7 allowlist. Swift tests and both app builds pass; physical BLE
and secure B7 restore UI remain open. See [read qualification](../qualification/secure-profile-read.md).

Latest E07 secure active-profile preflight: the experimental authenticated
route admits only manufacturer INFO `07 00 00`. The debug native probe reads
the active index twice after its secure saved-profile backup. Compiled GATT
sanitizers, 100 Core Swift tests (one skip, no failures), both app builds and
two matching opt-in target builds pass. The normal profile editor is unchanged;
secure restore, physical BLE and durable behavior remain open. See
[qualification](../qualification/secure-active-profile.md).

Latest E07 secure profile restore client: the experimental Mac/iPhone view
now imports a private target archive, requires an exported current archive
and owner confirmation, then rechecks firmware, all settings and saved
profiles, and the active index before one guarded B7 inactive-profile write.
The existing transaction demands exact acknowledgements and two B6 durable
readbacks. Full Swift tests and both app release builds pass. Physical BLE,
durability and manufacturer coexistence remain unverified; no controller
write was performed. See [app qualification](../qualification/secure-profile-restore-app.md).

Latest E07/GCU-08 native IMU calibration: the Mac/iPhone views now use the
existing manufacturer command after a fresh exported settings backup and
twice-read preflight, then check only the two gyro-offset fields, save once
and verify all nine blocks twice. The four focused transaction tests pass;
live Bluetooth exchange, actual motion calibration and power-cycle
persistence remain unverified. No controller firmware or settings were
changed. See [qualification](../qualification/native-imu-calibration.md).

Latest E07/GCU-08 native trigger calibration: the Mac/iPhone views now use
HHL's existing hover START_ALL and STOP commands after a bound private backup
and two full preflight reads. The owner samples both triggers, then the app
checks their ranges, saves once and verifies all nine blocks twice. The
120-test Core suite (one owner-local skip) and two Apple tests pass. Physical
ADC quality, live Bluetooth exchange and power-cycle persistence remain
unverified. No controller firmware or settings were changed. See
[qualification](../qualification/native-trigger-calibration.md).

Latest E07/GCU-08 native stick calibration: the Mac/iPhone views now reuse
HHL analog START/STOP after a private backup and two complete preflight
reads. Both sticks' enabled angle slots must exceed the production threshold.
Unlike the manufacturer flow, the native transaction restores the owner's
prior response curves in live RAM before a checked save. Core transaction,
layout and app build tests pass; live Bluetooth, actual centering, physical
travel and reboot persistence remain open. No firmware or settings were
changed. See [qualification](../qualification/native-stick-calibration.md).

Latest E06/GCU-08 Mac installer hardening: the existing dedicated Firmware
plan tab now requires a pinned, regular-file installer launcher before its
bounded plan-only check. Its existing guided-update button requires a
separately pinned launcher. The exact owner-local package passed the focused
plan test. The rebuilt Mac tab loaded the owner package and displayed a
successful plan-only result. The package's older default pair prompted a
visible warning to read the actual controller versions first. A physical
pair check and any installation remain open. No firmware or controller
settings changed. See
[qualification](../qualification/native-installer-plan-ui.md).

Latest E07/GCU-07 release diagnostic: the Mac and iPhone release views now
expose a manually started secure-service check using the existing probe's
read-only request set. It reports the firmware pair and battery state, and
reads one manufacturer block. The optional secure editors remain debug-only.
The 127 Core tests (one owner-local skip), two Apple tests and both release
app builds pass. The protected installed pair has no secure service; live
Apple pairing, bond persistence, radio coexistence and physical readback
remain unverified. No controller image or settings changed. See
[secure BLE service](secure-ble-service.md).

Latest E09/E12 scheduler capacity correction: a ninth required or motion
registration previously set a completion bit without entering its eight-slot
run list, blocking report readiness. The prior source reproduces the failure;
the corrected production scheduler passes ASan/UBSan and leaves all existing
task counts and modeled timings unchanged. Protected-wake target compilation
passes; no device image was installed. See [capacity qualification](../qualification/task-registration-capacity.md).

Latest E07/GCU-08 secure release UI: the existing guarded authenticated
host, profile, RGB, turbo and face editors now compile in the Mac and iPhone
release views behind a default-closed disclosure. A closed disclosure always
starts the read-only default scan. The installed firmware lacks the secure
service; live Apple pairing, private export, settings writes and HHL
coexistence remain physical gates. No controller image or settings changed.
See [native app boundary](native-config.md).

Mac controller studio continuation: the native Mac app now centers an original,
interactive GCU-R4K graphic based on the owner's private front photo, with
local housing/button/stick appearance, the six actual RGB groups, simulated
profile and status scenes, direct D-pad/face mapping handoff, and group-color
editing through the existing
guarded HHL settings flow. Rear/shoulder views are schematic. Live input,
live LED state and full-window visual QA remain unverified; this is app source
only and does not close the firmware wake or Change Grip defects. See
[qualification](../qualification/mac-controller-studio.md).

Mac RGB telemetry continuation: a default-off GCU V1 firmware option now
publishes a bounded, read-only post-brightness driver frame over versioned
WebUSB. The Mac studio recognizes it during the live USB test and otherwise
labels its lighting as a preview. Source, protocol and rendering tests pass;
the protected installed firmware lacks the extension. Physical USB and LED
matching require separate flash authorization. See
[telemetry evidence](../qualification/mac-led-frame-telemetry.md).

Mac USB profile-switch continuation: the manufacturer's PROFILE SWITCH has a
source-qualified, backup-bound Mac path with an exact separate command gate,
one attempt, double profile and settings readbacks, and uncertain-outcome
handling. Physical GUI switch/persistence remain untested; no settings were
written during this increment. USB rename/copy still need a safe profile
archive for the protected firmware or owner use of HHL Gamepad Config.

Mac per-mode analog mapping continuation: the native USB page now prepares
analog trigger or stick-direction input to button/D-pad mappings with rapid
or threshold activation through the existing backup-bound settings
transaction. Offline byte-layout and simulated rendering tests pass; physical
save and power-cycle persistence remain open. The app catalog now includes
the firmware's Switch and Wii flick outputs with an enum compile gate.
Analog-to-analog and other advanced outputs remain app gaps supported by
HHL Gamepad Config.

Mac analog routing continuation: analog trigger/stick-direction inputs can now
be prepared for analog output destinations with full analog, threshold or rapid
behavior. The guarded settings transaction, per-mode byte-diff tests and
manufacturer enum gate cover this source path. Physical save/readback/restart
still require an authorized acceptance session. Digital-to-analog and advanced
mapping remain HHL-app workflows.

Mac button-to-analog continuation: the USB mapping page now prepares a fixed
analog output when a digital button is pressed, using the same backed-up
settings gate. Offline byte-diff tests cover supported profiles and reject
invalid hardware/layout/value combinations. Physical save and persistence
are still pending. This closes the four ordinary source/destination mapping
directions in the Mac editor; advanced manufacturer mapping workflows remain
to be audited separately.

Mac native USB profile rename: the four-slot manufacturer command now has a
separate gate and backup-bound app workflow with double profile and settings
readback. Offline stateful and gate tests pass. Physical GUI rename and
persistence remain unqualified; USB copy of an inactive slot is still absent.

Mac bounded USB profile copy: source now supports copying an inactive profile
into the currently active, exported-backup-bound slot. It does not overwrite
an inactive destination over USB without an independent backup. Physical GUI
copy, settings readback and restart persistence remain unqualified.

Mac firmware-center correction: a same-pair package selection is now shown as
read-only and cannot open the guided updater, matching the packaged planner
and owner launcher's actual behavior. A forced same-image reinstall remains
an unimplemented workflow requiring a separately qualified install plan and
physical recovery acceptance.

Mac firmware-center recent packages: app-local preferences now list up to
five package paths after the read-only trusted plan succeeds. Reopening one
always invalidates its prior verification and requires a fresh package check,
connected version match and private backup. Installed-version history and
same-image reinstallation remain separate gaps.

Mac observed-version history: successful double-pass USB snapshots now record
the observed RP2040/ESP32 pair and time in local preferences under a hashed
controller identity. The firmware center can select an observed pair only if
the current package contains it. This is readback history, not proof that a
package is intact or the controller still runs that version; all package,
source-pair and private-backup checks run again. No calibration, keys or raw
controller address are stored in preferences.

Mac installer execution gate: the existing unified owner launcher rejects
`--execute` before any write, so the app now explicitly disables its guided
Terminal handoff rather than presenting it as a working installation route.
Read-only manifest and image verification, backup export, observed versions
and independent recovery access remain available. A qualified, recovery-aware
write route is still required for Mac-integrated installation; separately
qualified closed-case owner tools remain external.

Mac client lifecycle QA: a stateful USB simulator now exercises the actual
asynchronous Mac client's capture, guarded nine-block restore and fresh
connection readback. It also checks stale-backup refusal and a single save
attempt with uncertain outcome after acknowledgement loss. This is not a
physical GUI save test and does not qualify controller persistence.

Mac transient diagnostic trace: the USB page can read and export the existing
opt-in 0xB8 wake/disconnect ring. The read-only USB gate permits only its three
pages, and the parser requires one coherent generation across them, retrying
a torn snapshot. The stateful Mac client and packet tests pass. This is a
short RAM history, not persistent reset logging; a battery shutdown clears it.
Physical GUI trace read/export remains unqualified.

Mac post-install verification: after the guided Terminal handoff, the app can
read USB again and compare the requested RP2040/ESP32 versions, device identity
and all nine manufacturer settings blocks against its pre-install private
backup. It reports changed block names without exposing private contents.
Offline tests cover matching, wrong version/device, all changed blocks and
corrupt archives. A controller that cannot enumerate still needs the
independent recovery kit; physical GUI and install acceptance remain open.

Mac public wireless inventory: the USB hardware page now shows the reported
ESP32 module part, startup response state, update support and radio version
from the manufacturer's static block. Live connection parameters remain a
separate diagnostic gap. No private host address or key is displayed.

Native Mac app functional-parity audit: see the
[capability matrix](../qualification/mac-app-capability-matrix.md). Current
source has guarded fitted-trigger, snapback and optional axis inversion
editors, live configuration input decoding, and manufacturer haptic test.
Priority app gap: guarded WebUSB editing, save and verification for the protected
installed firmware. The new Mac USB path can double-read and export all nine
settings blocks; the exact reader passed a non-writing physical USB test,
while GUI export and all edit/save paths remain physically unqualified. A
guarded same-device backup restore workflow now passes stateful USB fault
tests without writing the physical controller. Seven basic typed Mac editors
now prepare changes through that transaction; the remaining input remap,
calibration, custom extension and other HHL editors still need USB integration
and physical acceptance.
Follow with full per-mode HHL input editing and a physically tested
read/edit/save/power-cycle lifecycle. The installed firmware and private
controller data remain untouched by this app work.

Mac mapper parity continuation (2026-12-29): the USB editor now covers all four
ordinary source/destination directions, filters optional Switch and GameCube
outputs by the manufacturer's configuration markers, and limits Steam and Wii
destination lists to fitted hardware and the selected Wii extension family.
An isolated, confirmed per-mode default reset reuses the manufacturer's own
command and checks one-profile scope, SAVE_ALL and double readback. Its C
packet gate never admits DEFAULT_ALL. Source, stateful USB and offscreen view
tests pass; no physical Mac mapping save, reset or restart persistence has been
qualified. Full advanced HHL mapping controls and a supervised GUI lifecycle
remain outstanding.

Mac controller-centric continuation (2026-12-29): selecting a pictured control
and choosing Map or Calibrate now opens the verified USB editor directly when a
snapshot exists. The selected mapping or analog controls are placed near the
top, while the ordinary USB page retains all editors. The hardware inventory
path is exercised through a stateful virtual controller; a simulated full-page
render and targeted navigation/lifecycle tests pass. This does not qualify a
physical GUI edit or persistence, and it does not change the installed GCU.
The focused page now presents the required private backup export first, and
the Mapping and Calibration categories link to native USB without requiring
a pictured-control selection. Optional authenticated BLE editors remain.

Mac notch parity continuation (2026-12-29): the existing guarded one-notch
angle-map editor is now available through native USB for both sticks, with a
physical/output angle plot, snap and distance controls. It uses the same
bound archive and guarded save path. Source and simulated visual tests pass;
full-map restructuring and physical GUI persistence remain open.

Power-policy storage finding (2026-12-29): the R4K 1 MB flash reserves 64 KiB
at the top, four of its 16 sectors outside the record pool. Twelve sectors
remain; the current record schema has 11 IDs and requires at least one spare
sector for an interrupted-write-safe update. Adding a separate policy ID
without changing the layout would violate the compile-time safety assertion.
Investigate a versioned extension to an existing optional record, including
downgrade behavior, before exposing a persistent standby setting in the Mac
app. This is an unresolved firmware/storage design issue, not proof that the
hardware cannot support a configurable policy.
The later `GID2` source increment resolves the storage issue for a
**disconnected ship timer** by reusing the existing manufacturer gamepad
reserved field. It does not yet implement a configurable powered-standby
policy; that option still requires current measurement and wake acceptance.

Mac RGB parity continuation (2026-12-29): the USB settings page now offers
native color swatches for the six fitted GC Ultimate V1 LED groups. It reuses
the existing HHL RGB block editor and guarded backup/save/readback workflow;
offscreen rendering and source tests pass. The preview does not claim measured
LED output, and a physical GUI edit and restart remain unqualified.
