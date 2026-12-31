# Leviathan Firmware completion roadmap — GCU-R4K

The [offline completion checklist](offline-completion-checklist.md) is the
current per-gap execution queue. The 69-row [Mac capability matrix](qualification/mac-app-capability-matrix.md)
remains the source/protocol/UI/test/physical inventory; neither source coverage
nor the 4808 full-option rehearsal is a release acceptance result. The
[V5 macro codec and player](qualification/macro-v5-isolated-codec.md)
now live in the opt-in production library source set and prepare a future
all-mode storage/runtime path. An opt-in source build validates V5 records,
retains their V1-V4 prefix read-only, and plays their mode-specific assignments
from a startup-only bank. The frozen release candidate does not enable that
playback. Production protocol, Mac control and recovery migration remain
incomplete. The [current requirement trace](qualification/leviathan-traceability-20261230.md)
classifies the firmware and application requirements separately. The
installer/private-restore fault harness now covers all prewrite gates, a
radio-only mixed-pair stop, post-consent flash drift and an interrupted
sector readback. These are simulation results; installed 4805/0xB005 is
unchanged.

**Installed Mac increment 0.2.4:** the non-private diagnostic export now uses
the existing complete USB snapshot when BLE is unavailable. Its bounded
availability gate, redacted report encoder and USB-only offscreen render pass.
The signed app was installed with the same bundle identity and its previous
version archived. Its running GUI showed real 4805/B005 and exported a
redacted USB report. This does not change controller firmware or resolve the
separate CoreBluetooth authorization issue.

**Verification checkpoint, 2026-12-30:** a read-only USB capture of the
connected controller confirmed installed RP2040 `1798534805` and ESP32
`0xB005`. The Leviathan Mac USB transport read all nine manufacturer settings
blocks and the public hardware/profile status without saving or flashing.
The installed public static block also advertises AUC1 and AOR1; the Mac
read-only workflow decoded both saved choices. GID2, GOR1 and GFM2 were absent.
The post-brand full-option `1798534808` build with Capture + Power profile
selection and host-forget failure handling reproduced its BIN/UF2 digests in two independent target builds; it
remains an **uninstalled source rehearsal**. Its package records
the exact CMake feature profile, because the same numeric firmware version can
also identify a default-feature image. The [coordinated physical acceptance
sequence](qualification/leviathan-release-acceptance.md) begins with the
installed 4805 wake/Grip test and separates the later candidate and recovery
gates. The owner was asked for that no-writing console observation; no result
is presumed while it is pending.

**Brand migration:** Leviathan is the custom product name for the existing
HandHeldLegend GC Ultimate V1 hardware. Firmware version semantics, external
controller identities, recovery artifacts and the installed diagnostic remain
unchanged. See the [brand guide](brand/leviathan.md).

## Owner execution order, 2026-12-30

Complete offline firmware implementation and automated qualification before
the next coordinated Switch 2 console session. Keep the installed
`1798534805 / 0xB005` diagnostic and its wake/Grip plan intact. E02/E14
remain open, but their physical event evidence does not gate independent E15,
E16, E17, E18, RGB, profile, installer, power or Mac application work. Do not
change the wake or Grip policy speculatively. Defer Switch 1 wake until the
remaining Switch 2 firmware is complete. No controller firmware or settings
write is authorized by this ordering change.

E17 production turbo/macro-to-output-lighting integration coverage passes.
The extracted production dongle tick also passes local queue-admission,
busy-link and app-slot freshness tests under sanitizers; RF delivery remains
physical and a full virtual dongle peer is still open.
E18 now has off-by-default Plus/Minus programming for turbo, bounded macros,
Switch remapping and safe RGB cues. This is source and virtual qualified but
not installed or physically accepted. E16 now includes a versioned BA/2
Capture + Power profile target in addition to Capture + D-pad, while the
existing mode and recovery chords retain priority. The two-second hardware
power latch still needs physical measurement. E15 Mac access must
distinguish USB data from external power before any console-mode takeover.
After offline implementation, prepare one integrated release and coordinate
the physical tests in a single qualification phase.

## Current owner priority, 2026-12-29

The owner's physical console evidence is **Switch 2 only**. Switch 1 wake
research and artifacts remain preserved under FW-04/E10, but its further
development and physical qualification are deferred until all other firmware
functions are complete. iPhone application work remains outside this release.
The protected pre-diagnostic baseline is `1798534803 / 0xB005` with an
owner-private backup. The owner separately authorized one RP2040-only 4805
diagnostic installation, now installed. No further persistent firmware write
is authorized by this plan.

Execute the remaining firmware work in this dependency order:

1. **Switch 2 lifecycle (FW-02, E02/E14):** identify the second-start
   white-only wake skip and distinguish the Switch Change Grip/Order command
   from an ACL loss. Prove wake, gameplay reconnect, intentional sleep
   shutdown, and player-slot release on repeated physical cycles. The
   source-only `1798534805` diagnostic supersedes uninstalled `4804`, whose
   startup cue can be hidden by the Auto LED frame. The correction is a
   discriminator, not a wake or Grip fix. Its target, independent clean
   rebuild and owner-local recovery package pass integrity checks. The
   4805 was installed after a fresh read-only device probe and separate owner
   authorization. Postflight confirms unchanged protected flash; physical
   Switch 2 wake and Grip discrimination remain open.
2. **Measured resources and consolidation:** use the [current linker and
   buffer inventory](qualification/firmware-resource-inventory-20261229.md)
   before substantial additions. Reuse the mapper, record store, RGB rules,
   WebUSB handler and HCI bridge. Measure per-core stack, heap, queue and CPU
   headroom on the final integrated candidate before setting release budgets;
   no mode or recovery code is removed solely for apparent memory savings.
3. **Automatic Mac access and profile startup (new E15/E16):** preserve the
   manufacturer USB identity and all console modes while providing an
   explicitly requested management transition from a booting application.
   Make two-second Power startup and last successful profile selection
   conditional on actual hardware power-latch timing. Reserve L/R + Plus,
   pairing, ROM and mode chords. Persist only changed profile selections and
   use a validated default on missing/corrupt data. Integrate the Mac controls
   only when firmware capability detection and durable readback work.
4. **Output-reactive lighting and on-controller programming (new E17/E18):**
   consume logical output transitions after mapping, turbo and macros; do not
   treat repeated equal HID reports as presses. Bound RGB work and prioritize
   battery/update/fault indications. Add a three-second Plus+Minus programming
   mode with safe input suppression, transactionally saved turbo, mappings
   and bounded macros, explicit cancellation, RGB feedback and a concise
   guide. Reuse the same profile representation in the Mac app.
5. **Integrated acceptance (FW-03/FW-05):** one feature-flagged pair, HHL
   compatibility, recovery-aware installation, source/binary reproducibility,
   relevant regression and coordinated Switch 2 physical tests. Switch 1 wake
   resumes only after this gate; no claim of physical validation follows from
   source tests or a simulated device.

The exact missing dependencies are the Switch 2 wireless event/wake stage,
actual RP2040 per-core runtime high-water, ESP32 linked/runtime resource
data, and hardware power-latch behavior. They are **unknown**, not proven
hardware limits. The four new requirements are tracked in
[the enhancement ledger](enhancement/backlog.md). Avoid speculative fixes to
the installed wake policy before the discriminator identifies the first
failed stage. Any diagnostic or release installation requires separate,
explicit owner authorization.

**Rebaseline: 2026-12-28.** This is the execution plan for the active
firmware-completion Goal. The detailed historical evidence remains in
[`development-roadmap.md`](development-roadmap.md) and
[`enhancement/backlog.md`](enhancement/backlog.md). Those files are evidence
ledgers, not additional work queues. Package IDs `FW-01` through `FW-05` are
stable. Complete a package's acceptance gate before marking it complete.

The owner subsequently requested macOS app visual improvement as a secondary
workstream whenever firmware progress needs physical participation. That
request supersedes the earlier limit on companion-app visual work, while
firmware remains the priority and iPhone development remains deferred. The
running-app visual increment and its remaining live Bluetooth gate are in
[macOS app visual qualification](qualification/mac-app-visual-qa-20261229.md).

The physically installed pair is RP2040 diagnostic `1798534805` with ESP32
`0xB005`, verified after its authorized installation. The earlier RP2040
`1798360006 / 0xB005` pair remains a preserved known baseline. Working Switch
compatibility, battery display, manufacturer settings, private calibration and
recovery images are protected. The Change Grip/Order shutdown candidate remains
disabled and uninstalled. No new firmware may be flashed without separate
owner authorization.

## Scope and test economy

- Deliver one integrated RP2040/ESP32 firmware pair and its recovery-aware
  installation package. Reuse the present host store, RGB engine, profile
  integration, face automation, secure configuration service, HHL handlers,
  Mac tools and qualified tests. Fix defects found by evidence.
- Preserve all iPhone source and history. iPhone app development, signing,
  deployment and qualification are deferred to a separate assignment. Do not
  count them in completion or release acceptance.
- Keep the official HHL app usable for ordinary configuration. Retain the
  existing functional Mac backup/diagnostic/update path. The later owner
  request permits focused macOS visual work while firmware needs physical
  evidence; no framework migration or wireless firmware updater is required
  by this release.
- **Closed-case rule:** while the controller boots and communicates, use its
  USB software commands for RP2040 ROM entry, the HOJA updater and ESP32
  ALTFLASH, and use software reboot or the external Power button to return.
  Never direct the owner to access SW14/SW15/SW16 on a booting controller,
  including when a cable-only probe fails. Stop the probe or installation,
  diagnose the cable and software state, and keep the shell closed.
  Hardware switch access is reserved solely for a controller that cannot boot.
  If it boots but USB does not communicate, diagnose the cable and software
  state while keeping the case closed. A software entry route depends on the
  running application and must never be described as an independent recovery path. Each future
  installer must keep the software route available and test it before writes.
- **Nonbooting exception only:** do not recommend opening the shell for a
  failed USB probe, wrong mode, radio failure, updater failure or other
  malfunction while the controller still boots. A flash plan must first
  prove exact image identity, application-slot boundaries, protected-region
  preservation, private-data backup and a closed-case return/resume path.
  Stop before a write if any of these checks fail. Even those precautions
  cannot guarantee recovery from an application that never reaches USB;
  reserve hardware ROM access for that nonbooting exception.
  See [boot-failure containment](qualification/boot-failure-containment.md)
  for the installed-loader evidence and the remaining valid-image risk.
- Reuse previously passing source tests when the relevant code and dependencies
  are unchanged. Run affected tests after each change, then one final combined
  target/HHL/package regression. Use a coordinated physical session for ROM
  preflight and backup, a focused diagnostic install only if live disconnect
  evidence cannot be captured otherwise, and one integrated release install.
- Protect the original and current firmware images, private pairing and
  calibration outside public Git. Keep one canonical `gcu-v1-enhancements`
  branch in each personal fork; commit and push each qualified package and
  verify clean, matching local/remote tips. Preserve unfinished branches in
  verified bundles before removing them.

### Hidden-button software equivalents and limits

| Hardware action | Working-application route | Current evidence and limit |
| --- | --- | --- |
| SW14 reset | USB reboot command through `settings_config_command_session`, or `picotool reboot -a` after software ROM entry | Source exposes reboot; ROM-to-application return was physically checked on installed `0006`. A dead application cannot process the USB command. |
| SW15 held during SW14 reset (RP2040 ROM) | Cable-only `GAMEPAD_CMD_RESET_TO_ROM_BOOTLOADER` | Same-port ROM entry, read-only record access and normal return passed on installed `0006`. This entry is application-dependent. |
| SW16 radio upload | Cable-only `GAMEPAD_CMD_ENABLE_BLUETOOTH_UPLOAD` selects ALTFLASH/onboard CH340 | ESP32 ROM flash-ID and same-port normal return passed on installed `0006 / B005`. This entry is application-dependent. |

The existing HHL board configuration supplies a second **external-button**
entry route if WebUSB configuration stops working but the application still
reaches its boot-input scan: hold the physical **L shoulder + Plus** during
startup for the HOJA USB updater, or the physical **R shoulder + Plus** for
ESP32 ALTFLASH. The firmware calls these digital inputs ZL/LB and ZR/RB;
they are distinct from the analog trigger readings. These are the board's
`usb_bootloader_code` and `baseband_update_code` in `rp2040/gcu_1/main.c`.
`hoja_init()` captures input before `boot_init()` checks the two chords, and
the RP2040 target enables `hoja_use_bootloader`. Both external-button routes
passed a supervised, non-writing physical entry and return check on the
installed `1798360006 / 0xB005` pair. L shoulder + Plus enters the HOJA
updater, **not** immutable RP2040 BOOTSEL ROM. Both chords depend on
a running application and intact input scanning; neither replaces the
application-independent ROM fallback for an application that cannot boot.
Recheck the same-port entry/return path after a relevant application change.
Never instruct hidden-switch access while the
controller or its USB updater still boots.

The complete release installer must offer these software routes first and
fail closed on a wrong pair, USB port, image or private backup. It must verify
normal return after every probe and image write. Never claim that software
can execute after the RP2040 application is unable to run or communicate; in
that exception the preserved immutable ROM/hardware route is the last resort.
No release can guarantee that an untested image will never fail to boot.
The unified installer source backend now uses software ROM entry/exit and the
HOJA application updater. Its generic private resume receipt and same-port
RP2040 updater continuation are source-tested, but normal pair execution
remains disabled until the exact packaged continuation is qualified on the
controller and mixed-pair radio recovery is established.
The [SRAM watchdog-expiry diagnostic](qualification/ram-startup-watchdog.md)
passed its offline transitions and a supervised no-write physical check: the
installed loader entered the HOJA updater after natural watchdog expiry,
then returned to the unchanged application. This does not qualify the
uninstalled guard-enabled application or arbitrary nonbooting firmware.
Qualify a changed-sector private top-area write and ROM readback through
software BOOTSEL after separate write authorization. The
older hardware-button entry check remains fallback evidence without requiring
the owner to reopen a booting controller for a routine qualification repeat.

## Five dependent packages

| Package | Remaining implementation | Qualification and physical gate | Active engineering | Physical time | Dependencies and deliverable |
| --- | --- | --- | ---: | ---: | --- |
| **FW-01 Recovery and private data** | Reuse the owner kit, top-area backup and bounded restore. Close gaps in owner-operated closed-case backup, exact device binding, optional-record preservation and post-restore verification. Keep `hosts-v1` installation blocked until its restoration is truly qualified. | Exact packaged fault-injection and offline Mac run; read-only normal USB, both independent ROM paths, complete private backup and return to stock operation. A full top-area restore/readback and calibration/pairing proof requires a separately authorized physical write. | 16–32 h | 3–8 h | First. Deliver a checked backup/recovery package and a precise installation gate. ROM access or owner attendance may determine the schedule. |
| **FW-02 Switch 2 lifecycle and Change Grip/Order** | Resolve E14 from the actual HID/GAP event; retain intentional sleep shutdown and bounded recovery from transient loss. Integrate the existing wake and low-battery/power code only after the installed pair's repeat behavior is established. | Capture menu, sleep and transient-loss events; test repeated wake, menu control, battery/charge, HHL and shutdown/current on the exact candidate. Use SRAM diagnostics where possible; any diagnostic flash needs separate consent. | 24–50 h | 5–12 h | FW-01 backup gate. Deliver qualified disconnect policy and wake/power behavior. Unknown console disconnect event is the key uncertainty. |
| **FW-03 Existing feature integration** | Consolidate exact-bond multi-host selection, profile handoff, RGB, turbo, face sequences and the existing authenticated BLE configuration service. Repair integration defects only. Retain ordinary HHL and functional Mac configuration; leave iPhone source untouched. | Target and production-handler tests for records, callbacks, report modes and fault cases; one actual HHL app virtual run, then coordinated physical two-console, LED, input, configuration and persistence tests. | 36–80 h | 6–14 h | FW-01 record recovery; FW-02 wake/disconnect policy. Deliver one feature-flagged integrated candidate with private-data schema and HHL compatibility. |
| **FW-04 Switch 1 wake and ESP32 backend — deferred** | Preserve the isolated RF/backend research and resume after the other firmware requirements. No current Switch 1 wake development or physical qualification. | Later SRAM/ROM, HCI, RF timing/enrollment/wake/gameplay trials; require evidence and owner decision before any hardware-limitation exclusion. | 40–160 h, deferred | 4–20 h, deferred | Prioritize Switch 2 lifecycle, Mac access, profiles, RGB and programming first. Highest uncertainty; no guarantee of feasibility or duration. |
| **FW-05 Integrated release** | Pin the final firmware pair, feature flags, record layout, dependency revisions, manifests, hashes and owner installer. Optimize only measured input, radio or power bottlenecks. Keep rollback and protected baseline available. | One affected-test sweep plus final combined build, HHL virtual app, exact-package recovery/fault trial and physical USB/BT, wake, legacy modes, latency/current, configuration and long-run acceptance. | 32–72 h | 8–20 h | FW-01–04 decisions. Deliver one recoverable release and explicit pass/fail qualification, with clean synchronized forks. |

The ranges exclude waiting for hardware access, consent and defect-driven
rework. They are remaining estimates, not actual time already spent. Sum:
**148–394 active engineering hours** and **26–74 owner-assisted physical
hours**. An optimistic full result is about **175 hours** with favorable radio
evidence; a realistic planning envelope is **270–340 hours** plus scheduling;
a pessimistic result is **470+ hours** if the ESP32 RF path or physical faults
require extended work. The critical path is FW-01 recovery evidence → FW-02
actual disconnect/wake evidence → FW-03 integrated candidate → FW-05 physical
acceptance. FW-04 may dominate or invalidate the calendar ETA because the
Switch 1 RF backend is unresolved. These are engineering estimates, not a
promise that software can overcome a hardware limitation.

## Backlog disposition and minimum remaining evidence

| Backlog | Reused completed work | Minimum remaining implementation and qualification | Package |
| --- | --- | --- | --- |
| E01 baseline | Installed images, hashes, private backups and kit exist. | Verify current attached identity before a new physical test; preserve unchanged baseline. | FW-01 |
| E02 Switch 2 wake | Installed own-bond wake and isolated source/target tests. | Repeat exact installed wake and automatic gameplay return; check any changed power/host path on final pair. | FW-02, FW-05 |
| E03 host database | Versioned ID 5, guarded controls, deferred capture and virtual flash tests. | Restore private host data; complete physical two-host enrollment and power-cycle persistence. | FW-01, FW-03 |
| E04 host selection | Exact-bond manual/Auto routing, profile handoff and modeled reconnect tests. The extracted HID callback plus patched FLOSS simulator passed seven cases, including confirmed Switch 2 profile selection and wrong-key rejection. | Physical host choice, wrong-key, timeout and first-report tests; additional HAL event checks only if physical evidence identifies a gap. | FW-03 |
| E05 RGB | Event-driven ID 8 renderer and config route; source tests. Focused and full-option target builds passed 12 and 20 linked disconnect cases; the full-option radio task propagated/cleared modeled pairing/fault context. The extracted HID callback routes exact confirmed Switch 1/2 bonds to their RGB contexts. | Measured LED current and input impact, plus physical console and profile transitions. | FW-03, FW-05 |
| E06 updater/recovery | Checked manifests, private backups, ROM adapter, app-only USB updater and fault tests. | Qualify exact closed-case routine path and independent ROM/top-area restoration; package final pair. | FW-01, FW-05 |
| E07 configuration | Shared protocol, guarded Mac flows and manufacturer handlers exist. | Keep firmware secure-service/HHL/Mac paths functional; verify actual HHL and Mac exchanges. Defer all iPhone app work. | FW-03, FW-05 |
| E08 automation | Face turbo/sequences, safe profile, record IDs and report-mode guards; offline tests. | Final mode/regression and physical timing, persistence and cancellation checks. | FW-03, FW-05 |
| E09 performance | Button scan baseline and targeted transport/scheduler fixes. | Measure whole-path latency, jitter, report freshness and power on stock/current versus integrated pair; optimize proven bottlenecks. | FW-05 |
| E10 Switch 1 wake | Isolated protocol, ROM/HCI probes, policy and ESP32 link experiment. | Determine exact RF/backend feasibility; implement and physically prove wake plus gameplay if feasible. | FW-04 |
| E11 physical acceptance | Historical ROM and Switch 2 observations. | Coordinate current-version recovery, wake, multi-host, configuration, power and legacy-mode trials. | FW-01–05 |
| E12 release | Reproducible builds and targeted sanitizers/report tests. | Final exact-source candidate, packages, full affected regression and owner acceptance report. | FW-05 |
| E13 secure BLE | Default-off level-4 authenticated service and fault tests. | Prove live Mac pairing/security and HHL/gameplay coexistence; no wireless flashing. | FW-03 |
| E14 Change Grip/Order | Default-off event candidates, RAM trace and modeled controls. | Capture actual console event, implement matching shutdown rule, verify sleep/transient reconnect and player-slot release. | FW-02 |

## Execution ledger

| ID | Status | Evidence and next gate |
| --- | --- | --- |
| FW-01 | In progress | The connected installed pair is `1798534805 / 0xB005`; read-only USB versions and nine blocks passed on 2026-12-30. Closed-case RP2040 ROM, ESP32 ROM flash ID, exact bootloader/private-area reads, software updater return and one consented changed-sector restore have physical evidence. Full owner-private top-area restoration, mixed-pair recovery and application-independent recovery after both applications fail remain unqualified. Preserve the existing owner-only images and backup; `hosts-v1` installation remains blocked. See [recovery rebaseline](qualification/fw-01-recovery-rebaseline.md) and [release acceptance](qualification/leviathan-release-acceptance.md). |
| FW-02 | In progress, physical evidence pending | Installed diagnostic `1798534805 / 0xB005` has not passed repeated Switch 2 wake or Change Grip/Order acceptance. Prior attempts showed white-only startup without wake and immediate player-1 reclaim; the actual recurring wake gate and console disconnect event remain unresolved. Preserve yellow wake and white reconnection meanings. The coordinated no-writing 4805 observation is pending; implement a correction only after the recorded event identifies the failing path. See [diagnostic evidence](qualification/wake-grip-diagnostic-20261229.md) and [release acceptance](qualification/leviathan-release-acceptance.md). |
| FW-03 | In progress, source qualified | The full-option `1798534808` integrated source rehearsal reproduced its BIN/UF2 hashes in two independent builds at 496,652 B application flash and 139,752 B linked primary RAM. It includes the corrected output-RGB priority and a production HHL host-forget error path; the exact three-pair package remains read-only. A successor owner-local rehearsal binds the unchanged firmware to a rebuilt Mac app and an explicit same-pair reinstall planner; 55 package hashes and exact plan-only checks passed. The packager reopens and validates the signed Mac app archive before accepting the pair. The pinned official HHL app previously passed 27 production-handler virtual operations and retained optional settings through 64 saves. The Leviathan Mac app builds and its guarded USB/BA startup-shortcut path passes stateful tests. This is uninstalled source evidence: physical configuration, input, LED, two-host, power and Switch 2 regression qualification remain. See [unified rehearsal](qualification/leviathan-unified-plan-20261230.md), [startup shortcuts](qualification/startup-profile-chords.md) and [release acceptance](qualification/leviathan-release-acceptance.md). |
| FW-04 | In progress | Isolated controller-only policy and hybrid link builds remain source-only. The closed-case ESP32 ROM fingerprint physically matched four CSB code entry points against both pinned Espressif ROM ELFs. A SRAM-only HCI probe on installed `0xB005` then reported standard Classic broadcast and synchronization-train command and feature support, with unchanged normal firmware return. Its exact tested UF2 is preserved in the ignored owner-local `GCU-R4K-NS1-Classic-Caps` directory with a checked SHA-256 manifest. A [standard HCI review](enhancement/switch1-wake-research.md) found that Truncated Page and broadcast-data commands alone do not expose the raw framing and subslot handoff described by the Switch 1 wake analysis. A minimal stock-BTDM pure-RAM ESP32 diagnostic also failed to link within IRAM, so that specific non-writing path is not viable. Neither result establishes a radio hardware limitation. Initialized controller layout, raw RF timing and wake/gameplay handoff remain unverified. No ESP32 backend or Switch 1 wake was installed. Do not substitute speculative code in the integrated image. |
| FW-05 | Not started | Release only after earlier packages' decisions. |

FW-01 offline supplement: the production host serializer and RP2040 record
pool passed a combined ASan/UBSan flash-simulation test across a modeled
application-only replacement, including a torn host payload and a complete
payload with an unwritten sector tail. See the
[recovery evidence](qualification/fw-01-recovery-rebaseline.md). The bounded
changed-sector restore passed physically; independent nonbooting recovery and
the `hosts-v1` install gate remain open.

FW-01 trial preparation: a source-only, fail-closed stale-sector trial now
selects one older record with two other fallback copies, changes only its
unused tail byte, and restores the exact original sector through the checked
ROM backend. Synthetic interruption and exact-byte tests pass. The owner
capture received its owner-only device-bound flash-ID receipt through the
physical `--bind` check. The closed-case launcher provides owner-supervised
ROM reads, RAM-only flash ID and normal USB return. A bounded physical trial
was then separately authorized and passed; the independent nonbooting recovery
gate remains open.

2026-12-29 physical supplement: the exact closed-case package completed a
read-only device-bound `--bind` against the installed pair, returned to normal
USB, and preserved all nine settings blocks. The package checksums and 205
release-preflight tests passed after a macOS picotool argument-order fix. The
receipt is owner-only. The binding made no controller write; see the
[binding and Switch 2 session](qualification/closed-case-binding-20261229.md).
The owner reproduced intermittent yellow-then-white versus white-only wake
starts, and Change Grip/Order reclaiming player 1. The separately authorized
one-sector trial then changed an older record's unused tail byte, read it
back, restored the exact original sector, verified the full 64 KiB, and
returned to unchanged normal firmware and settings. The Mac independently
observed `GCU 1` afterward. Actual console event capture remains open.

FW-02 diagnostic supplement: the existing optional RAM grip trace
now records wake-admission stages without addresses or keys, and its optional
visual cue groups failed startup stages while preserving yellow advertising
and white reconnection meanings. Enabled and disabled RP2040 targets, focused
sanitizer tests, trace client tests and linked-hook emulation pass. The owner
authorized the exact app-only image, whose closed-case installation and USB
readback passed. A live trace-client defect caused by interleaved input
reports was corrected and validated with seven client tests and a hardware
read; Switch 2 evidence is still pending. See [combined diagnostic](qualification/wake-grip-diagnostic-20261229.md).
The BQ25180 ship-mode driver also now retries short I2C writes within its
existing 20-attempt bound. Its production-code sanitizer test and both target
builds pass; the link to the intermittent wake failure remains unproven.
See [ship-mode qualification](qualification/ship-mode-short-write-20261229.md).

FW-02 physical follow-up: the owner reproduced a white-only no-wake startup
and purple Change Grip/Order channel close on installed `1798534800`; wireless
USB cable attach did not enumerate WebUSB, so the volatile trace was lost on
return to USB mode. A refined source-only `1798534801` diagnostic now marks
mode-ineligible startup pink and a same-handle peer HID close followed by
local GAP `0x16` green-cyan. Focused sanitizer/stress tests, reproducible
target builds and the packaged non-writing updater probe passed. Its private
nine-block snapshot and installer are owner-local. The owner separately
authorized and installed this one app-only diagnostic; firmware and all nine
settings blocks read back intact. FW-02 remains open pending the coordinated
wireless trial; the current physical evidence does not justify enabling the
Grip shutdown rule.

FW-02 installed-diagnostic result: `1798534801` woke the Switch once with
yellow, then failed on later blue-once/white-only starts. Change Grip/Order
still immediately reclaimed a player slot. During one failed start, a signed
Mac passive scan saw no addressed native wake beacon; this does not identify
the failing startup guard. A read-only record check found the expected running
pair, valid native record and matching Classic host, then returned to normal
firmware. Source review found that a late Classic timeout can hide the
installed diagnostic's startup-failure cue. The source-only correction and
focused tests pass, but no corrected image is installed. An accurate wake
stage and the menu's final GAP event are still needed before enabling a
policy change. See [physical diagnostic evidence](qualification/wake-grip-diagnostic-20261229.md).
The owner then authorized one `1798534802` RP2040-only diagnostic installation.
The checked closed-case package verified its exact app readback, unchanged
bootloader/private area, running `1798534802 / 0xB005` pair and all nine
settings blocks. This image repairs diagnostic cue ordering and repeated
peer-close display only; it does not implement wake or Grip behavior changes.
The coordinated wireless observation remains the FW-02 decision gate.
That observation repeated blue-once/white-only no-wake and purple then
immediate Change Grip reconnect on `1798534802`. A second source-only visual
ordering correction now retains a late startup cue for eight seconds after it
is submitted to RGB; focused tests and the `1798534803` target build pass. This image
is uninstalled. The actual failed wake gate and final menu GAP event remain
unresolved, so neither behavioral fix can yet pass physical acceptance.
The owner later authorized the checked `1798534803` app-only diagnostic. Its
closed-case installation read back correctly, preserved the bootloader and
private area, and reported `1798534803 / 0xB005` with all nine settings blocks
unchanged. Wireless cue, wake and Grip evidence on this image is pending.
The owner tested `1798534803`: failed wake remained blue-once then white,
without a yellow or separate startup-failure cue; Change Grip produced purple
on each entry but still immediately reconnected. The exact wake admission
failure and final GAP reason remain unknown. The build includes and calls the
strong wake hook after trace initialization, so an absent build symbol does
not explain the observation. No Grip shutdown behavior is enabled.
The owner confirmed ordinary Switch sleep on this installed image fades out
without purple in a no-write comparison. However FLOSS can emit the same
peer-first HID close for an explicit L2CAP Disconnect Request and an ACL link
loss, so purple alone is not a safe shutdown discriminator. A source-only combined `1798534804`
diagnostic now separates those close origins and shows the matching GAP
reason, as well as HCI advertising completion versus an early power abort.
Its affected FLOSS host, visual, compiled callback and target build tests
pass, including 19 flag-off compiled callback scenarios. It is uninstalled
and not an accepted behavioral fix.
The isolated Grip shutdown branch now arms only for an explicit remote L2CAP
channel close. Its compiled target passed 28 callback scenarios, including an
ACL-loss negative control; the default-off target passed 19, and the pinned
FLOSS host suite passed 9/9. This remains source-only and cannot establish
the Switch menu's actual event or wake failure cause. The app's secondary
visual increment builds and has 127 passing shared tests and two passing
Apple client tests; live Bluetooth configuration is still unavailable on this
Mac. The connected controller remains in normal USB mode on `4803 / B005`.
The owner is away from the console, so no new physical wake or Grip trial is
available. No new persistent write is authorized.

FW-01 write gate: both the closed-case `--restore` path and the isolated
private restore entry now require the device-bound flash-ID receipt before
any private-flash write. The closed-case launcher rejects an unbound capture
before USB ROM entry; the entry rechecks the flash ID in ROM. Focused source
tests pass. The capture is bound locally, and only the bounded, restored
trial sector was written during the 2026-12-29 physical qualification.

FW-04 interface check: the installed `0xB005` bridge offers serial link
statistics and standard HCI, but no live CSB descriptor, clock or controller
function-table query. The prepared flash-resident state probe is uninstalled;
both dual-mode and BR/EDR-only pure-RAM stock-controller probes exceed IRAM
(by 168,844 and 125,948 bytes respectively). Continue a different RAM-bootstrap
architecture or qualify an isolated diagnostic application after the recovery
gate and separate installation authorization. Neither result establishes a
radio hardware limitation or Switch 1 wake.

To resume from any checkpoint: inspect this ledger, both clean branch tips,
`docs/enhancement/backlog.md`, the exact installed pair and private kit. Execute
only the next incomplete package's unmet work; do not rerun unaffected suites
or flash without a new explicit owner authorization.

Mac app source continuation while physical firmware testing is unavailable:
an original, selectable GCU-R4K front drawing now follows the owner's private
turquoise-shell photo. Local appearance presets, six physical RGB groups,
profile/condition lighting preview, direct D-pad/face mapping handoff and
guarded base-palette editing reuse the existing configuration code. The owner
photo remains private. See
[controller studio qualification](qualification/mac-controller-studio.md).
The installed firmware and source-only wake/Grip diagnostic are unchanged;
physical wake and Grip defects remain open.

Mac application functionality continuation: the
[capability matrix](qualification/mac-app-capability-matrix.md) is the current
HHL parity inventory. Guarded fitted-trigger, snapback and axis-direction
editors, production live-input decoding, and a manufacturer motor-test control
are source-qualified. A native Mac USB path double-reads manufacturer
settings and exports a private device-bound backup; its safety gate, fault
tests and live non-writing USB read of the installed pair and public hardware
inventory passed. A guarded
backup restoration path and seven basic typed USB editors pass simulated
save/failure tests but have no physical write acceptance. Remaining USB typed
editing and GUI file export,
broader per-mode input editing, and physical configuration round trips remain
open. This work changes
only the application; it neither installs `1798534804` nor closes FW-02.

Current source-only E16 follow-up: the existing optional Capture+D-pad startup
selector now queues a durable last-profile selection through the existing
profile task, with no write when that profile is already saved. A missing
selected record falls back to slot zero. The production virtual controller
passed restart, no-op, torn-write and corruption cases under ASan/UBSan,
including a combined host-profile build; the optional RP2040 target linked and
the Mac shortcut tests passed. See [startup shortcuts](qualification/startup-profile-chords.md).
The Mac normal-USB app now also has a capability-gated BA/2/BA/1 reader,
version-bound private export and guarded save with durable ACK and two
readbacks. USB bridge and stateful transport tests pass; physical editing is
not yet qualified. The connected installed 4805 remains unchanged.
This change is not installed and does not resolve the white-only Switch 2 wake
or Change Grip/Order behavior. The installed pair remains `1798534803 /
0xB005`. The exact `1798534804` diagnostic package has a fresh owner-private
backup and passed its non-writing updater probe; installation awaits separate
authorization. Switch 1-specific development is deferred.

FW-02 diagnostic correction, source-only: 1798534804 may hide its queued
startup cue because Auto renders a separate LED frame. The 1798534805
diagnostic overlays a pending one-shot cue on that frame while preserving the
installed behavior and the flag-off manufacturer path. It includes the 4804
channel trace and selects the installed 4803 / B005 pair as its source. The
target build, compiled trace/stress tests and closed-case installer tests pass.
This does not fix or explain the intermittent wake failure or Grip reconnect.
The installed pair remains 4803 / B005. Independent build, exact package,
non-writing preflight and new owner authorization gate any install.

Current FW-02 physical checkpoint: the owner authorized and installed only
RP2040 1798534805; ESP32 remains 0xB005. Its exact application and protected
flash readbacks passed. The packaged postflight falsely rejected a documented
RAM-only `GID1` idle-policy marker in block 0; the other bytes and blocks
matched, and a second updater read proved private flash unchanged. The
source installer now recognizes exactly that volatile marker and its focused
tests pass. The owner has the coordinated Switch 2 wake/Grip test instructions.
No second flash, rollback or production fix is authorized. The first failed
wake stage and the Grip disconnect's final GAP reason remain unknown until
that physical session.
