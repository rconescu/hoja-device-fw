# Leviathan offline completion checklist

This is the execution ledger for the firmware and macOS application Goal, as
of 2026-12-30. The [69-row application matrix](qualification/mac-app-capability-matrix.md)
is the per-capability checklist; the [release feature checklist](leviathan-feature-completion.md)
tracks firmware and cross-component gates. The matrix's UI, Tx, Rd, Ed, Sv,
Err, QA and Hw columns
separately track source controls, protocol path, readback, validated editing,
durable save, failures, automated tests and physical qualification. A `Y` in
source columns does **not** mean the installed firmware exposes that option.
The matrix's 89% UI and 94% row-level QA figures count a partial row as half;
they are neither finished-feature nor physical-qualification percentages.
The [requirement trace](qualification/leviathan-traceability-20261230.md)
classifies each firmware group and points to the matrix's per-control evidence.
On 2026-12-30 the installed 4805/B005 public static block was read without a
settings write: AUC1 and AOR1 are present and their saved values decode;
GID2, GOR1 and GFM2 are absent. This corrects the previous assumption that
all optional editors require 4808. No physical GUI save was performed.

Protected installed pair: RP2040 `1798534805`, ESP32 `0xB005`. The uninstalled
full-option `1798534808` pair is an [integrated source rehearsal](qualification/leviathan-unified-plan-20261230.md),
not a deployment candidate. No controller flash or persistent setting write is
authorized during this offline phase. Switch 1 wake and the iPhone app are
outside this release scope; preserve their source and research.

The [V5 macro codec and player candidate](qualification/macro-v5-isolated-codec.md)
now resides in the opt-in production library source set and passes the same
host/record-pool tests. A source-only startup path validates V5 and exposes
its legacy profiles read-only, preserving the suffix from V4 saves. A separate
opt-in source build plays validated V5 assignments after the existing input
pipeline, including Wii and N64; the staged release image does not enable it.
Versioned configuration writes and Mac editing remain actionable offline;
private-record migration
and deployment also require complete physical recovery qualification. This
source candidate is not completed, release-ready macro functionality.

## Incomplete application rows: exact next evidence

The matrix covers the other 50 rows. For each row below, implementation and
protocol state are in the matrix; this table identifies what *still* closes
the gap. `Offline` means independently actionable; `Physical` means source
work must not be called complete merely because it compiles.

| Matrix capability | Next action and acceptance boundary | Lane |
| --- | --- | --- |
| Per-mode input remap: Switch | All 30 firmware output codes have exactly one digital or analog Mac route for fitted, nonreserved inputs. Fitted HHL capability gates remain. Test one official-app plus Mac round trip; do not write unsupported output codes. | Physical save |
| Per-mode input remap: other modes | All firmware output codes have exactly one digital or analog Mac route for XInput, SNES, N64, GameCube, SInput and all Wii profiles. Verify a physical save per distinct codec rather than every cosmetic choice. | Physical save |
| Stick angle/notch output map | Keep physical input calibration points immutable in the Mac editor; verify HHL's calibration workflow independently. Adding/removing measured physical points requires a separately justified, calibration-safe editor. | Physical calibration; optional offline editor only after evidence |
| Gameplay input latency | Configuration USB arrival intervals are not gameplay latency. Measure input edge to report queue and radio/USB delivery using synchronized physical instrumentation; report console response separately. Never relabel the existing stream metric. | Physical instrumentation |
| Output-reactive RGB | Priority fade reset and real-state fake-peer admission tests pass. Measure actual LED diffusion, NES/SNES PIO timing, current draw and input latency before enabling the option in a release. | Physical qualification |
| Shutdown/powered standby | Source GID2 only controls disconnected battery ship timeout. Do not enable powered standby until actual latch/current and Switch sleep behavior are measured. | Physical prerequisite |
| Bluetooth identity/link parameters | The existing BLE configuration service reports its own negotiated interval, latency, MTU and PHY while connected. Classic gameplay link parameters are not exposed. Capture the physical gameplay link and establish a diagnostic need before adding a separate HCI query and Mac protocol; do not label configuration-link parameters as gameplay timing. | Physical radio evidence before source extension |
| Wake strategy/reconnection preference | Existing B1/B2 stores confirmed type, wake choice, profile and priority; manual/automatic selection exists. Define any additional preference against observed Switch 2 lifecycle events before extending the persistent schema. | Physical prerequisite |
| Profile import/export | HJPP v2 now exports validated fitted-control mappings with exact firmware, hardware and input-schema binding, while v1 remains compatible. The guarded inactive-slot B7 simulated save/readback passes; verify a physical Mac GUI import, restart persistence and HHL coexistence. | Physical restore |
| Arbitrary macro/cancellation | B5 V4 supports bounded digital sequences and documented mode limits. The opt-in V5 source has a guarded versioned write protocol, Mac editor and startup-only playback. All ten mode-specific V5 player-to-serializer paths pass under sanitizers. Complete combined mapper/scheduler/transport qualification and private-record restoration before release migration; reboot-after-save and live playback remain physical gates. | Offline combined-path work, then physical private-record and mode acceptance |
| Active nine-block restore | Simulated durable readback passes; physical GUI save and power-cycle comparison are required before calling restore complete. | Physical |
| Factory/stock restoration | Retain independent kit as the recovery authority; integrate progress only after exact full private-data and mixed-pair physical recovery gates pass. | Physical prerequisite |
| RP2040 guided installation | Read-only plan works. Keep execute disabled until independent recovery and private restore gates pass; then qualify one exact package and post-install pair/settings comparison. | Physical prerequisite |
| ESP32 guided installation | Same, including interrupted radio write and compatible RP2040 handoff. | Physical prerequisite |
| Downgrade/reinstall/history | History and plans are read-only. The new explicit same-pair reinstall plan includes both writes and rollback stages; ordinary same-pair selection remains no-write. Real execution depends on host-record and both-processor recovery gates. | Physical prerequisite |
| Nonbooting ROM recovery | Prior independent ROM access evidence is retained. A booting application's software ROM request does not prove recovery after both applications fail. | Physical prerequisite |
| Interrupted update/resume | Descriptor state is only a warning. Keep reviewed standalone-kit resume and no automatic retry until exact interrupted physical install can be recovered. | Physical prerequisite |
| Reset/error history | B8 volatile trace exports; it clears on power loss. A durable history requires a separately budgeted, wear-safe design; never imply the volatile trace survived reset. | Offline design only if justified |
| Light/dark/resize | Existing offscreen screenshots include minimum, typical and large layouts. Review on an unlocked Mac with accessibility contrast and live device state. | Physical GUI |

## Firmware and integration queue

| Priority | Work | Current source evidence | Closure gate |
| --- | --- | --- | --- |
| 1 | Recovery, installer, optional private records | Closed-case paths and one changed-sector trial; exact 4808 package verifies offline. | Full private-area restore and mixed-pair recovery physically qualified before any `hosts-v1` deployment. |
| 2 | Switch 2 repeated wake and Change Grip/Order | 4805 diagnostic installed; yellow wake and white reconnect cues preserved. | Coordinated [Session A](qualification/leviathan-release-acceptance.md) event evidence, then a targeted source correction and repeated physical acceptance. No speculative fix. |
| 3 | E15 automatic Mac management | Normal USB discovery, guarded software mode switch and updater routes exist. | Cold no-A attach and wireless-running cable attach measured; preserve wired legacy modes and HHL descriptors. |
| 4 | E16 startup and profiles | BA/2, durable last profile and virtual flash tests exist; PMIC supplies the nominal Power hold. | Actual Power timing, chord precedence, power-cycle persistence and Mac/HHL save. |
| 5 | E17 RGB and E18 programming | Optional production engines, guarded Mac controls, sanitizers and target builds exist. | Integrated fault/regression tests, physical LED/current/timing, Plus/Minus usability and persistence. |
| 6 | Multi-host, secure BLE and power/performance | B1/B2 host metadata, optional authenticated service, GID2 policy and report-freshness fixes exist. | Finish source security/compatibility boundaries; physical radio, battery current and latency evidence. |
| 7 | Final integrated release | Deterministic 4808 source package exists but is explicitly uninstalled and not deployable. | After gates above, rebuild exact source, verify both maps, app/signature, HHL and recovery package; seek separate owner installation authorization. |

## Work performed this offline continuation

- Closed the offline same-pair planner gap: `--reinstall` is explicit and
  valid only when source and target name the same verified pair. It plans
  both processor writes, keeps the radio-before-Core order, and includes
  interrupted-stage recovery for both. The ordinary same-pair selection
  still plans no write. The Mac firmware page exposes a guarded read-only
  reinstall choice; the owner launcher requires the separate word
  `REINSTALL`. Existing packages without the new planner reject that option,
  and `hosts-v1` plus unified execution gates remain closed. Focused Python
  and Swift tests passed: 221 installer/preflight cases (five optional skips),
  344 Mac app cases (six optional skips), and three candidate-packager cases.
  A freshly packaged owner-local 4808 rehearsal verified 55 file hashes;
  its exact launcher and Mac trusted runner passed ordinary and explicit
  same-pair plans. Candidate `hosts-v1` and `--execute` rejection were also
  checked against that package. No controller operation was performed.

- Extended the linked RP2040 reconnect emulator to execute the production
  RGB console-context setter and reader instead of stubbing the setter. A
  current `GCU_RECONNECT_GRACE=ON`, `GCU_RGB_RULES=ON` target build passed 12
  session-close cases with `--rgb-context` requiring the RGB symbols. The
  exact full-option 4808 source profile reproduced its earlier BIN hash and
  passed 20 cases; the legacy non-RGB binary passed 18 existing cases. This
  closes the modeled disconnect-to-lighting-context wiring check. A second
  compiled-target test exercised the production radio task: modeled fault
  and pairing context reached RGB rules and cleared after expiry/exit.
  The extracted HID callback and patched FLOSS simulator passed seven host
  cases, including confirmed Switch 2 profile/RGB selection, secondary
  Switch 1 RGB selection and changed-key rejection. Physical LED behavior,
  real host choice and input timing remain open.

- Fixed the E15–E18 backlog table so the E16 continuation is outside its rows.
- Expanded the production installer/restore state-machine fault harness to
  cover every prewrite gate, a radio-only mixed pair after RP2040 prewrite
  failure, stale private flash after consent and a partial first-sector write.
  The affected release-preflight suite passed 215 tests, with five optional
  owner-package tests skipped because no exact installer package was selected.
  All cases are simulated; no physical write or ROM operation was performed.
- Rechecked all six `SHA256SUMS` entries in the exact 4807 offline rehearsal
  and all entries in the owner-local standalone recovery kit; both manifests
  passed. This verifies stored bytes, not restoration on a nonbooting board.
- Added a read-only RP2040 link-map budget gate to the normal board build:
  manifest-bound BIN at most 75% of application FLASH, linked RAM high-water
  at most 70% of primary RAM, and both 2 KiB scratch-bank stacks present.
  Synthetic rejection cases and a fresh default-option board build pass:
  434,140 / 978,944 B application FLASH and 131,100 / 262,144 B linked RAM;
  both scratch stacks remain 2,048 B. These are
  provisional *static* headroom limits; runtime stack/heap, CPU, radio and
  input timing still need instrumentation or physical measurement. The 4807
  package does not include its link map, so its previously recorded 496,796 B
  FLASH / 139,752 B RAM cannot be newly certified by this tool without a
  build-derived map.
- Checked the Mac's nine per-mode digital and analog output catalogs against
  the complete firmware code ranges: every code appears in exactly one editor
  route, with no overlap. Six focused Swift tests pass. HHL's fitted-output
  constraints and the existing guarded save remain; physical Mac/HHL edits
  are still unverified.
- Reused the current 4807 deterministic-build, signed-app, HHL virtual-session
  and output-RGB source evidence where no relevant source changed. This
  avoids treating a repeated unchanged test as new qualification.
- Corrected the optional output-reactive RGB priority boundary: masked frames
  now clear the previous fade as well as pending edges. The focused sanitizer
  host suite passes, including a suppressed release and immediate return to
  gameplay. This changes uninstalled opt-in source only; physical LEDs and
  timing remain unverified.
- Built the full 4807 option set twice with the RGB correction; BIN and UF2
  hashes match across independent directories, and the 496,836 B FLASH /
  139,752 B linked-RAM image passes the new static budget gate. The separate
  owner-local `Leviathan-Integrated-Source-Rehearsal-1798534807-rgb-priority`
  package passes all six file hashes and Mac ZIP integrity. It is explicitly
  marked **do not install** pending recovery and physical acceptance gates.
- Expanded the production dongle link-slot host test from an acceptance stub
  to the real output-RGB state machine and a fake peer receiving report bytes.
  It verifies that dropped, busy and configuration slots do not create false
  logical presses, while accepted repeated reports deduplicate. ASan/UBSan
  pass. RF delivery and physical LED timing remain outside this model.
- Added a checksum-valid mutation test for every byte of the portable profile
  payload, exercising both rejected and accepted edits. Accepted files may
  change only tuning, motion, haptic and documented RGB bytes in one inactive
  slot; identity, calibration, mappings, other slots and opaque bytes remain
  unchanged. Three focused Swift profile tests pass. This strengthens the
  existing restricted portable format; full cross-device mapping import still
  needs its own semantics and is not silently enabled.

- Added optional HJPP v2 portable fitted-control mappings. A public hardware and
  firmware signature, input-schema markers, output-code bounds and canonical
  zeroing exclude absent/unsupported and reserved HOME/Power slots. Existing
  HJPP v1 remains readable. Production C layout assertions, focused Swift
  negative tests, a stateful USB inactive-slot restore and the full Mac test
  suite pass. Physical GUI import and power-cycle persistence remain open.

- Extended optional B5 macro playback to common face/D-pad slots in the
  five previously supported non-Switch modes, with `GFM2` capability
  advertisement. Shoulder/trigger codes and Wii/N64 stay excluded. Production
  sanitizer, mode-policy and Mac capability tests pass; see
  [qualification](qualification/shared-dpad-macro-offline.md). Installed 4805
  remains unchanged; physical gameplay and cancellation are unverified. The
  updated owner-local integrated rehearsal package passes all six hashes and
  ZIP integrity, but is marked do not install.

- Audited shared-layout V3 cancellation and fixed a D-pad edge that could
  leave a face-triggered sequence active. The new assertion fails on the prior
  library and passes with the fix; three sanitizer tests, report-mode policy,
  eight serializer tests and two reproducible full-option builds pass. The
  `gfm2-cancel` owner-local package supersedes `gfm2-final` for offline review;
  it has six verified hashes and an intact app ZIP, but remains uninstalled.

- Bound the actual 4805 installed-baseline image and corrected 4807 image into
  one owner-local, read-only unified installer rehearsal. The exact package
  passes 55 file hashes, three-pair compatibility preflight, the 217-test
  installer suite and the Mac trusted-launcher test. Both host-record and
  execution gates reject the 4805-to-4807 transition before hardware access;
  see [evidence](qualification/leviathan-unified-plan-20261230.md). This closes
  the stale-pair package inventory gap, not the physical recovery gate.

- Corrected the Mac firmware center's plan result: a verified recovery gate now
  appears as an installation blocker, separately from package corruption. Its
  nine-block settings export explicitly excludes pairing keys and private radio
  records. Added a source receipt to the signed Mac app and independent firmware
  and app provenance checks in the package builder. The current owner-local
  `Leviathan-Integrated-Plan-1798534807-app-provenance` contains the same 4807
  firmware bytes and the updated app. Focused Swift and packager tests, app and
  firmware builds, exact package hashes, preflight and expected plan rejection
  pass. It remains a read-only rehearsal; physical recovery and wake/Grip gates
  are unchanged.

- Found that the production HHL Forget Host callback ignored a failed patched
  FLOSS bond deletion and could still clear the saved manufacturer pair. It
  now preserves the pair/key for retry on a radio storage error and accepts a
  missing bond as already forgotten. Six production-callback/virtual-flash
  cases, host routing, WebUSB, the patched FLOSS suite and two reproducible
  full-option 4808 builds pass. The exact owner-local `4808-forget` package
  passes all 55 hashes, three-pair preflight and Mac launcher tests, but its
  host-record and execution gates reject installation. HHL physical Forget
  Host behavior remains untested; 4805 stays installed.

- Moved the one-off archived Mac app validation into the unified rehearsal
  packager. For every 4808-or-newer candidate it now rejects unsafe ZIP paths,
  missing resources, a changed upgrade identity/source receipt, missing arm64,
  an external libusb link or a broken code signature before packaging. Three
  focused tests and the exact owner-local 4808 archived app pass. This does not
  enable installation or replace physical Mac/HHL qualification.
- The Mac keychain currently lists Apple Development signing identities, but
  no Developer ID Application identity. The owner-authorized Leviathan 0.2.3
  app was Apple Development signed, installed into `/Applications`, launched,
  and read the installed 4805/B005 controller over USB; prior signed app copies
  remain in local rollback archives. A distributable notarized Mac app still
  needs an appropriate distribution identity and notarization access. The
  CoreBluetooth client remained at `.unknown` / authorization `.notDetermined`
  on this Mac despite the Bluetooth adapter and visible Leviathan permission
  toggle being on. A post-launch, user-triggered manager check also did not
  receive a ready callback. Live BLE configuration remains unqualified; see the
  [traceability report](qualification/leviathan-traceability-20261230.md).
- Added 50,000 deterministic malformed/boundary B2 frames to the production
  saved-host control harness. The queued handler retained a loadable record,
  its exact bonded MAC/key and a valid manual/automatic selection after every
  frame. Both host C tests passed with AddressSanitizer and
  UndefinedBehaviorSanitizer, and again with ThreadSanitizer. This is protocol
  fault evidence, not a physical two-console pairing or radio test.
