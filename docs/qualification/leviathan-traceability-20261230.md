# Leviathan requirement trace — 2026-12-30

This is a source and evidence audit, not a release acceptance certificate.
Installed hardware was read over USB as RP2040 `1798534805` / ESP32 `0xB005`.
The full-option `1798534808` image is an **uninstalled** source rehearsal.
The [69-row Mac capability matrix](mac-app-capability-matrix.md) remains the
per-control trace: `UI`, `Tx`, `Rd`, `Ed`, `Sv`, `Err`, `QA`, and `Hw` separately
record a functional control, production protocol path, readback, validation,
durable save, error handling, automated test, and physical evidence. `Y` in a
source column means the operation exists for a capable firmware; it does not
mean the installed 4805 exposes that operation.

## Firmware and cross-component requirements

`Implemented, awaiting physical` means production source and relevant offline
tests exist, but the integrated option set has not been installed. `Partial`
means a required behavior is absent or an acceptance-critical failure remains;
it must not be relabeled as a test-only gap. Source paths below lead to the
implementation, and qualification links identify the test boundary.

| Requirement | Firmware and protocol | Mac application | Automated evidence | Status and remaining physical evidence |
| --- | --- | --- | --- | --- |
| Battery level, charge, external power, protection | Existing battery, PMIC and fuel-gauge paths retained; no protection threshold edit | USB telemetry and hardware inventory | [Power qualification](gcu-05-power.md), Mac USB snapshot tests | Implemented, awaiting charge/discharge and low-voltage acceptance |
| Switch 2 wake | `rp2040/gcu_1/ns2_poweron_wake.c` and own-bond radio probe | Volatile wake trace view | [4805 diagnostic](switch2-diagnostic-session-4805.md), wake host tests | **Partial:** repeated white-only starts have failed; the exact failed guard and remedy are unknown |
| Wake-to-gameplay reconnection | Existing Classic transport and host handoff | Host and connection status | [Intermittent-wake analysis](gcu-05-intermittent-wake.md) and target callback emulation | **Partial:** successful and failed physical paths differ; repeat acceptance required |
| Change Grip/Order release | Volatile disconnect trace; permanent shutdown policy disabled | Trace export | [Event analysis](change-grip-order.md) | **Not implemented:** controller still reclaims player 1; capture the actual distinguishing event before fixing |
| Multi-console selection, confirmed identity, bonding and priority | Optional B1/B2 record and guarded commands in `library/HOJA-LIB-RP2040` | Saved-host editor and readback | [Host qualification](secure-host-selection.md), production callback simulator | Implemented, awaiting full private-record restore and two-console physical acceptance |
| Two-second Power startup | Existing PMIC latch and startup guard | Power setting/status | Startup guard and virtual power-cycle tests in `tests/gcu-qualification` | **Partial:** physical hold duration is hardware-controlled and has not been measured |
| Last profile and startup combinations | Optional BA/2 record and boot selection | Startup shortcut editor with BA/1 fallback | [Shortcut qualification](startup-profile-chords.md), Mac protocol tests | Implemented, awaiting cold-start and persistence acceptance |
| Plus/Minus standalone programming | Optional programming gestures, transactional save and feedback | Shared B3/B5/profile editors and guide | [Programming qualification](on-controller-programming-offline.md) | Implemented, awaiting physical usability and power-loss acceptance |
| Turbo and bounded macros | Optional B3/B5 production engines; [V5 source candidate](macro-v5-isolated-codec.md) validates records, exposes legacy profiles read-only, plays V5 assignments in an opt-in startup bank and has an isolated versioned write transaction | Guarded V4 and opt-in V5 editors, including first-migration probe | [V4 macro qualification](switch-macro-v4.md), [V5 transaction](leviathan-v5-config-offline.md), sanitizer and virtual-flash tests; all ten mode-specific V5 player-to-serializer paths | **Partial:** full mapper/scheduler/transport integration, private recovery migration and physical macro playback remain; V5 playback is disabled in the 4810 candidate |
| Output-reactive RGB | Post-remap logical-transition engine | GOR1-gated editor | [RGB qualification](output-reactive-rgb-offline.md), fake-peer admission tests | Implemented, awaiting optical/current/input-timing acceptance |
| RGB rules and requested frame | Optional rule engine and B9 requested-frame reply | Lighting editor and explicitly labeled preview | RGB state and production callback tests | Implemented, awaiting LED and charging-priority acceptance; requested frame is not measured light |
| Automatic Mac USB detection | Existing USB descriptor and optional AUC1 computer choice | Five-second descriptor scan and read-only capture | Stateful attach tests; **live 4805 USB read passed** | Implemented, awaiting cold no-A and wireless-running cable attach; installed 4805 already advertises AUC1 |
| Software-controlled USB mode changes | Manufacturer command and guarded same-device restart | Mode-switch control | USB command allowlist and re-enumeration simulation | Implemented, awaiting physical legacy-mode return checks |
| Authenticated BLE configuration | Optional level-4 secure service | Mac BLE client | Protocol and virtual-session tests | Implemented, awaiting live security/gameplay coexistence; installed 4805 has not been shown to expose it |
| Power management | GID2 disconnected battery ship timer; original protection retained | GID2-gated editor | [Timeout qualification](disconnected-timeout.md), restart simulation | **Partial:** powered standby policy requires latch/current and Switch-sleep evidence; installed 4805 lacks GID2 |
| Input latency and report freshness | Scheduler and queue corrections | Configuration stream interval estimate, accurately labeled | Target benchmarks, serializer and buffer tests | **Partial:** no synchronized gameplay input-edge-to-delivery measurement or acceptance |
| Manufacturer configuration | Existing WebUSB blocks, IDs and HHL handlers | Native USB configuration plus optional BLE editors | Pinned official HHL virtual production-handler run and Mac tests | Implemented, awaiting actual HHL/Mac edit-save-restart comparison |
| Unified upgrade, downgrade and reinstall | Manifest, exact package planner and guarded owner kit; write execution disabled | Read-only firmware center, private nine-block export, history and recovery link | [Exact package rehearsal](leviathan-unified-plan-20261230.md), installer fault tests | **Partial:** physical full private restore and mixed-pair recovery must qualify before execution is enabled |
| Independent recovery and factory restoration | RP2040 BOOTSEL, ESP32 ROM, owner-local kit | Opens kit; no false nonbooting guarantee | Kit hashes and emulated interruption tests | **Partial:** two ROM read-only routes and one sector trial passed; full private-area and mixed-pair restoration did not |
| Native Switch 2 wireless controller identity | Isolated protocol research; compatibility-mode gameplay is installed | No native-identity setting claimed | Existing protocol analysis only | **Not implemented:** native enrollment/gameplay protocol and radio timing remain unresolved; current release must not claim native identity |
| Switch 1 wake | Isolated research retained | No Switch 1 wake control offered | [Radio research](../enhancement/switch1-wake-research.md) | **Owner-deferred** until other firmware work is complete |
| Native iPhone application | Existing source preserved | Outside Mac scope | No release qualification | **Owner-deferred** |

## Mac application classification

The [matrix](mac-app-capability-matrix.md) contains all 69 application
capabilities and the exact per-row gap. Of those, 53 have a complete source UI,
12 a partial UI, one no UI, and three are inapplicable. Relevant automated QA
is complete on 60 rows, partial on six, absent on one, and inapplicable on two.
The missing UI/QA row is gameplay latency measurement: configuration USB
arrival intervals cannot prove controller-to-console latency. The partial
rows are stick angle/notch editing, powered standby, gameplay Bluetooth link
parameters, wake preference policy, arbitrary macros, factory restore,
RP2040/ESP32 guided writes, version rollback, nonbooting recovery, interrupted
updates and durable reset history. Their matrix notes state the specific
source, storage or physical prerequisite. There is no evidence that the
installed 4805 supports later GID2, GOR1 or GFM2 controls.

The live read-only Mac path passed five tests against 4805/B005: firmware and
all nine settings blocks, profile INFO, public hardware inventory (29 inputs,
six LED groups), input stream, and volatile raw/stick report-mode selection.
A further exact read confirmed AUC1 and AOR1 and decoded both saved settings;
this corrects the former assumption that those two controls required 4808.
It did **not** exercise GUI saves or pairing. A source-level cross-version
integration test captures old and candidate static reports through the real
`HojaUSBReadWorkflow`, confirms both pairs, keeps optional controls gated by
advertised markers rather than version numbers, and verifies no settings
write. The candidate side is simulated, not physical 4808 evidence.

The Apple Development signed Leviathan 0.2.0 application was installed in
`/Applications` with its existing bundle identifier. Its former local build
was retained in the owner-only rollback directory. The installed executable
launched and its USB screen displayed the real 4805/B005 pair, a matching
two-pass settings read, the AUC1/AOR1 choices and public hardware inventory.
Firmware plan/write controls remained disabled. The Mac Bluetooth adapter was
on, but the app initially displayed a generic unavailable state; the source
now distinguishes permission denial, radio-off, unsupported and transient
states. A live secure BLE configuration session is still unverified, and the
installed 4805 has not been shown to expose that optional service. The app
was refreshed through signed Leviathan 0.2.2, preserving each previous version
as a separate local rollback archive. Version 0.2.2 launched from
`/Applications` with the expected source receipt and controller identity.
CoreBluetooth remained at `.unknown`; its authorization API reported
`.notDetermined` after the bounded wait, although macOS System Settings showed
the Leviathan Bluetooth toggle on and the adapter was on. The app now displays
that precise state instead of a generic radio-failure claim. This is an open
Mac authorization/runtime integration defect; a live secure BLE configuration
session and GUI BLE edits have not passed. No controller settings write, radio
bond change or firmware flash was attempted during app qualification.
The installed Apple Development signed Leviathan 0.2.3 adds explicit "Check
Bluetooth access" actions for the normal and isolated secure BLE clients.
They recreate a manager only after application launch and issue no scan or
controller command. The button appeared in the running app; clicking it and
waiting through the bounded state check still yielded `.unknown` and
authorization `.notDetermined`, with no ready callback. This is a concrete
Mac Bluetooth authorization/runtime blocker for live BLE configuration, not
evidence that the ESP32 radio lacks BLE or that installed 4805 offers the
optional secure service. The USB path remained available.

Installed Leviathan 0.2.4 connects non-private diagnostic summary export to
the existing USB snapshot when BLE is unavailable. Its availability gate and
USB-only offscreen render pass. The running GUI exported a 205-byte JSON file
from the real 4805/B005 snapshot with no private-data keys; no live input
monitor was running, so optional telemetry was absent. This does not resolve
CoreBluetooth authorization or add a controller write.
Read-only Mac diagnostics on macOS 27.3.1 confirmed that the internal
BCM_4378B3 adapter is powered on with GATT support; the installed signed
0.2.4 bundle has the expected identity and Bluetooth usage description.
Neither observation changes the unresolved CoreBluetooth `.unknown` /
`.notDetermined` result. No permission database or radio setting was reset.

## Measured completion denominators

These are requirement-row coverage measures, not an estimate of engineering
hours or evidence of a finished release. A partial row receives **no** credit
in the "fully implemented" count; its separate fraction remains visible.

| Dimension | Fully covered | Partial | Absent or not qualified | Scope and limitation |
| --- | ---: | ---: | ---: | --- |
| Firmware implementation | 10/20 (50%) | 8/20 (40%) | 2/20 (10%) | Active firmware rows above; owner-deferred Switch 1 and iPhone excluded. Optional source is counted only for its stated bounded behavior. |
| Automated firmware qualification | 10/20 (50%) | 8/20 (40%) | 2/20 (10%) | Relevant production-path or emulation evidence exists for the ten implemented rows; partial tests do not close missing behaviors. |
| Mac application implementation | 53/66 (80%) | 12/66 (18%) | 1/66 (2%) | UI rows in the 69-row matrix; three inapplicable rows excluded. A half-credit display would be 89%, but does not mean 89% end-to-end complete. |
| Automated Mac qualification | 60/67 (90%) | 6/67 (9%) | 1/67 (1%) | QA rows; two inapplicable rows excluded. The half-credit display is 94%. |
| Cross-version read-only protocol | 2/2 (100%) simulated | 1/2 physically read | 4808 physical absent | Real 4805 USB snapshot and 4805/4808 production-code client fixtures; no 4808 controller installation. |
| Integrated physical acceptance | 0/1 (0%) | Installed 4805 has five read-only USB tests | 4808 uninstalled | The single full release session has not run. |
| Complete recovery acceptance | 0/2 (0%) | Both ROM paths read-only, one sector restored | Full private-area restore and mixed-pair recovery absent | Both required write/recovery proofs must pass before the installer gate opens. |

The current Mac test run passed 61 Mac tests (five opt-in physical tests
skipped), 275 shared-core tests (two owner-only tests skipped), and 12 Apple
render tests. The five physical USB tests were run separately with their
explicit non-writing opt-in and passed. No controller settings save or flash
was made. The automated firmware counts reuse prior unaffected target and
sanitizer evidence; this continuation did not rerun unchanged firmware builds.

## Open release gates

1. Capture installed 4805 repeated wake and Change Grip/Order evidence in
   [Session A](leviathan-release-acceptance.md), then implement and qualify
   the evidenced correction. Do not flash a speculative wake fix.
2. Qualify full private-area restoration and mixed-pair recovery in Session B
   before enabling any `hosts-v1` installation. A one-sector trial is not
   complete recovery.
3. After a corrected candidate exists, run one separately authorized
   installation and the full physical acceptance matrix in Session C.
4. Keep arbitrary all-mode macro storage and powered standby isolated until
   their recovery and hardware prerequisites are proven. Both are incomplete,
   not merely awaiting acceptance.
5. Qualify a Developer ID signature and notarization before public Mac app
   distribution. Local Apple Development signing permits supervised Mac use
   but is not a distribution credential.

No step here authorizes a controller firmware flash or settings save. The
installed 4805/B005 pair, calibration, pairing and standalone recovery kit
remain protected.
