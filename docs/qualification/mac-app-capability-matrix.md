# GC Ultimate V1 macOS application capability audit

Audit date: 2026-12-29. Sources: the current [HHL Gamepad Config](https://github.com/HandHeldLegend/hhl-gamepad-config) source at pinned HEAD `811c6e0` (local reference `.git/qualification/hhl-811c6e0/src/sections/registry.js`), `library/HOJA-LIB-RP2040/include/settings_shared_types.h`, `rp2040/gcu_1/board_config.h`, the modified firmware, and `apps/HojaConfig`. The production handlers and the macOS client were inspected separately.

**Transport boundary:** the Mac editor communicates through the optional authenticated BLE configuration service. The installed diagnostic firmware has not been shown to expose that service. The official HHL application uses the controller's WebUSB configuration interface. The Mac app now has a separate native USB page: it identifies the firmware and hardware, reads all nine manufacturer settings blocks twice, exports a device-bound private backup, and displays a bounded live input stream. Its normal read entry point rejects mutations; a separate settings entry point permits only bounded manufacturer block chunks and SAVE_ALL after the GUI has exported a fresh backup and the transaction has rechecked the exact current state. The exact app transport and reader passed a non-writing test against the connected GCU (`1798534803 / 0xB005`) after correcting the manufacturer's 64-byte USB report padding. The GUI export, guarded restore write and restart persistence paths remain physically untested. Thus `Y` below means a source-level UI and client path exists on a compatible opt-in firmware, **not** that the installed controller has completed the workflow. `P` means partial. `N` means absent. `—` means inapplicable. No row earns physical qualification from codecs or simulated devices.

Columns: **UI** functional control; **Tx** real firmware command path; **Rd** device readback; **Ed** validated edit; **Sv** persistent save and final read; **Err** explicit failure handling; **QA** relevant automated qualification; **Hw** physical Mac application test. State is Complete, Partial, Missing, Unsupported hardware, or Awaiting physical validation. The matrix includes user-requested features beyond the manufacturer's pages; it does not count HHL's optional games as controller configuration.

The USB path also has a separate exact-command gate for guided stationary IMU calibration. It is source and simulated-transaction qualified only; no physical calibration command or save was sent from the Mac app.

The manufacturer's four-slot PROFILE SWITCH now has a separate exact-command USB gate and Mac workflow. It requires a fresh exported private backup, rechecks the connected firmware and settings, sends one command, and compares both profile and settings readbacks. A lost acknowledgement is an uncertain outcome and is never retried automatically. This remains source and simulated-transaction qualified only; the installed controller has not received a profile-switch command from the Mac app.

The ordinary per-mode mapping path now has a stateful USB lifecycle test covering all four source/destination directions through capture, guarded save, readback and simulated restart. It exercises the Mac core transport, while a physical GUI save and power-cycle remain unqualified.

| Capability | UI | Tx | Rd | Ed | Sv | Err | QA | Hw | State / exact gap |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| Photographic front, seven housing renders, selectable appearance | Y | — | — | Y | Y | Y | Y | N | Awaiting physical visual validation; original app-local assets, front only |
| Controller discovery / selection | Y | Y | Y | — | — | Y | P | P | Partial; one identified GCU passed USB transport test, no multi-device selection or GUI acceptance |
| Authentication / private pairing token | Y | Y | Y | — | Y | Y | Y | N | Awaiting physical validation on opt-in firmware |
| RP2040 / ESP32 version | Y | Y | Y | — | — | Y | Y | P | Partial physical; USB workflow read installed 1798534803 / 0xB005, GUI display unverified |
| Hardware capability flags | Y | Y | Y | — | — | Y | Y | P | Partial; USB static read passed, full HHL flag set and GUI acceptance pending |
| Fitted L/R Auto / Analog / Mechanical | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; static capability and hover v1 gated |
| Digital ZL / ZR shoulders | Y | — | — | — | — | — | Y | N | Complete representation; these controls have no analog hardware |
| Dual-stage L/R trigger calibration | Y | Y | Y | Y | Y | Y | Y | P | Awaiting physical validation; native USB layout read passed, guided Start/Finish/save simulated only |
| L/R analog threshold / rapid-trigger mapping | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; USB editor is gated by detected analog trigger hardware and fitted mode |
| Per-mode input remap: Switch | P | Y | Y | P | Y | Y | Y | N | Partial; guarded USB digital-to-button, digital-to-analog, analog-to-button and analog-to-analog editors include firmware flick outputs. Advanced mapping remains HHL-only; no GUI save |
| Per-mode input remap: XInput, SNES, N64, GameCube, SInput, Wii | P | Y | Y | P | Y | Y | Y | P | Partial; guarded USB digital/analog source-to-button/analog destination editors cover fitted profiles. SNES has no analog destinations; advanced outputs remain HHL-only. Four modes decoded on installed GCU, no GUI save |
| Default wired / battery output mode | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; guarded gamepad edit |
| Stick center / edge deadzones | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation |
| Stick response curves | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation |
| Stick invert axes | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation only on firmware reporting invert allowed; current GCU board configuration does not enable it |
| Stick angle / notch output mapping | P | Y | Y | P | Y | Y | Y | N | Partial; one guarded notch at a time |
| Stick snapback filtering | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; guarded modes and cutoffs |
| Guided stick calibration | Y | Y | Y | Y | Y | Y | Y | P | Awaiting physical validation; native USB layout read passed, guided Start/Finish/save simulated only |
| Gyro / accelerometer sensitivity | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation |
| Stationary IMU calibration | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; native USB command and save transaction simulated, physical operation untouched |
| Live gyro / accelerometer raw view | Y | Y | Y | — | — | Y | Y | P | Partial physical; USB report decoded, GUI visualization unverified |
| Live buttons / trigger travel | Y | Y | Y | — | — | Y | Y | P | Partial physical; USB report decoded, GUI visualization unverified. Mac tester now has a stop control, a two-minute cap, faster raw/stick alternation and stale-highlight clearing; stateful client test uses the production read path |
| Live sticks before / after deadzone | Y | Y | Y | — | — | Y | Y | N | Awaiting physical validation; new report parser |
| Gameplay input latency measurement | N | N | N | — | — | — | N | N | Missing; config stream rate is not gameplay latency |
| Haptic intensity / trigger haptics | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation |
| Haptic test pulse | Y | Y | Y | — | — | Y | Y | N | Awaiting physical validation; native USB exact-command gate and simulated acknowledgement, no physical pulse |
| Six physical RGB group colors | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; preview is simulated |
| Manufacturer RGB effect, speed, brightness, idle glow | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation |
| Custom RGB status / profile / battery rules | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; opt-in extension only |
| Requested LED-driver frame feedback | Y | Y | Y | — | — | Y | Y | N | Awaiting physical validation on opt-in firmware; installed build has no 0xB9 response, so the app explicitly shows a lighting preview. This is a post-brightness requested frame, not measured optical output |
| Battery percentage / charging / charge complete | Y | Y | Y | — | — | Y | Y | P | Partial physical; USB report decoded, GUI visualization unverified |
| PMIC / fuel-gauge detailed diagnostics | Y | Y | Y | — | — | Y | Y | P | Partial physical; USB static inventory reads parts/status codes, live charge transitions and GUI unverified |
| Battery protection thresholds | — | — | — | — | — | — | Y | — | Unsupported as user setting; firmware safety limits must stay fixed |
| Bluetooth module identity / link parameters | P | Y | Y | — | — | Y | Y | N | Partial; USB now shows public module part, startup response state, update support and firmware version. Live link parameters still absent |
| Pairing key display/export | — | — | — | — | — | — | — | — | Intentionally unavailable; private records stay private |
| Saved host metadata / preferred host / console generation | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; opt-in extension |
| Wake strategy / reconnection preference editor | P | P | P | P | P | P | P | N | Partial; host priority/profile controls, no complete policy editor |
| Four on-controller profiles: read / switch / rename / copy | Y | Y | Y | Y | Y | Y | Y | P | Partial physical; native USB INFO read reported four slots on installed GCU. USB switch, rename and copy-into-backed-up-active-slot have separate source paths, but no physical write test. Copy into an inactive slot still relies on opt-in BLE or HHL |
| Saved profile private backup / inactive restore | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; opt-in firmware required |
| Arbitrary create / delete profile slots | — | — | — | — | — | — | — | — | Unsupported by fixed four-slot firmware schema |
| Profile import / export | P | Y | Y | P | P | Y | Y | N | Partial; a private same-device, same-firmware archive can restore its original inactive slot or copy any archived slot into another inactive slot while preserving the destination name. Cross-device migration and physical app restore remain unqualified |
| Console-specific profile preference | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; opt-in host record |
| Configurable startup profile chords | N | N | N | N | N | N | N | N | Missing firmware support; must protect recovery and mode chords |
| Turbo face assignments / period / duty | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; opt-in extension, profile 1 off |
| Turbo hold / toggle style | N | N | N | N | N | N | N | N | Missing firmware support; only bounded existing turbo mode |
| Two-button-triggered face sequences and timing | Y | Y | Y | Y | Y | Y | Y | N | Awaiting physical validation; at most 8 steps / 2 s |
| Arbitrary button macro / explicit cancellation policy | N | N | N | N | N | N | N | N | Missing firmware support; not advertised as working |
| Private active nine-block backup / restore | Y | Y | Y | Y | P | Y | Y | P | Partial; native USB double-read passed on device. Stateful Mac-client tests now drive capture, guarded restore, fresh-connection readback, stale backup and lost save acknowledgement; actual GUI export/write/power-cycle remain untested. Post-install comparison flags changed blocks without exposing their contents |
| Factory reset / stock restoration | P | P | P | P | P | Y | Y | N | Partial; opens independent kit, not integrated Mac progress |
| RP2040 package verification / guided install | P | P | P | P | P | Y | Y | N | Partial; exact connected source pair, fresh exported private backup, verified read-only plan and later USB pair, device identity and all nine settings-block comparison. The unified --execute gate rejects writes, so Mac guided install is explicitly disabled; separately qualified owner packages remain external |
| ESP32 package verification / guided install | P | P | P | P | P | Y | Y | N | Partial; same read-only plan as RP2040; unified execution disabled pending mixed-pair recovery qualification |
| Downgrade / reinstall / previous version management | P | P | P | P | P | Y | P | N | Partial; app-local USB observation history is scoped to a hashed controller identity and can select a pair found in a verified package. Package paths and every plan require fresh checks. Same-pair reinstall is blocked because the packaged planner emits no write; no confirmed install workflow |
| Independent ROM recovery for nonbooting app | P | — | — | — | — | Y | Y | N | Partial; standalone kit, may need physical buttons |
| Interrupted update detection / resume | P | P | P | P | P | Y | Y | N | Partial; delegated to kit, absent from Mac progress view |
| Configuration report-rate estimate | Y | Y | Y | — | — | Y | Y | N | Awaiting physical validation; config stream only |
| Reset and error history export | P | Y | Y | — | — | Y | Y | N | Partial; Mac can read and export the optional 16-event volatile 0xB8 wake/disconnect trace with consistent three-page snapshots. A full battery shutdown clears it; no persistent reset/error history exists |
| Diagnostic report export | Y | Y | Y | — | — | Y | Y | N | Awaiting physical validation; redacted firmware/telemetry JSON only |
| Appearance light/dark/window resizing | Y | — | — | Y | Y | — | P | N | Awaiting visual review on unlocked Mac |

## Qualification accounting and critical path

This inventory has 58 rows. Of the 55 rows with a meaningful UI, 38 have a source-level control, 13 are partial, and 4 are missing. Counting a partial control as half gives **81% UI coverage** (44.5/55); this is not end-to-end functional completeness. Of 56 rows with applicable automated qualification, 48 have relevant tests, 4 have partial tests, and 4 have none: **89% row-level automated coverage** (50/56), which likewise does not establish full workflow coverage. **12 of 55 applicable rows have partial physical transport/reader evidence; none has passed a complete Mac GUI read/edit/save/restart lifecycle.** These figures are audit bookkeeping, not release acceptance.

The matrix is a coverage inventory, not a claim that `Y` rows are complete on the installed device. Current source increments cover fitted triggers, Switch analog trigger activation, selected Switch face and digital mapping, motion sensitivity, the production live-input report decoder, snapback modes and cutoffs, capability-gated stick-axis inversion, the manufacturer motor test command, a redacted diagnostic export, and the native USB read path and guarded backup restoration workflow. Automated tests cover byte layout, no-op, capability rejection, reserved-bit preservation, USB read and settings-command gating, full double-pass read, torn-read failure, stale-backup rejection and uncertain-save handling, error cases and guarded save state transitions. A stateful Mac-client test now calls the real asynchronous client capture and restore methods with a simulated USB device and tests restart readback, stale state and lost save ACK. The opt-in physical test executes the app's actual USB connection and read workflow, compares two settings passes, decodes a live input report and reads all public hardware static blocks, but does not drive the GUI or write configuration. The simulated guarded restore uses production block packets and SAVE_ALL, but no physical setting was changed. Offscreen screenshots in `docs/qualification/screenshots/` show disconnected Hardware, Sticks, Diagnostics and USB pages; they are not proof of live operation.

1. Qualify the USB page, private export, and the seven basic guarded editors/restore in the GUI and on a supervised controller; then connect the remaining typed editors to the same USB transaction. Until ordinary edits and persistence pass on the installed pair, HHL parity remains blocked.
2. Close manufacturer parity gaps: all supported input modes, hover thresholds, snapback, axis inversion, HHL battery and wireless views, haptic test, and gamepad identity fields. Preserve guard checks and exact readback on every write.
3. Finish opt-in feature UI and protocol gaps only where the firmware actually implements them. Fixed profile count, arbitrary macros, and toggle turbo are firmware dependencies, not hidden app features.
4. Qualify a safe execution route before enabling Mac installation. The app requests a fresh private backup and can compare later USB firmware versions, device identity and all nine manufacturer blocks with the source snapshot, but the unified installer rejects `--execute`. The Mac app now shows plan-only status; see the offscreen [firmware center preview](screenshots/mac-firmware-plan-only.png). Keep application-independent ROM recovery and explicit flash authorization.
5. Run stateful transaction tests, locked/offscreen visual reviews, then one coordinated physical Mac-app/HHL round trip on compatible firmware. No controller flash occurs as part of this audit.
