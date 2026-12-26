# GC Ultimate V1 sequential development roadmap

This is the authoritative execution ledger for the enhancement Goal. Execute **one chunk per explicit owner request**. Stable IDs are `GCU-01` through `GCU-10`; do not renumber them. An individual chunk is not completion of the Goal. The physically working installed RP2040 `1798120004` and ESP32 `0xB005` pair remains protected. Persistent firmware writes always require separate owner authorization.

## Current-state inventory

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
6. Change the ledger entry to `Completed` only after the acceptance criteria and remote gate pass. If physical evidence is indispensable, record `Blocked`, the exact missing experiment and completed offline work; stop before the next chunk. Pause after each chunk.

## Chunk ledger

Status values are **Not started**, **In progress**, **Blocked**, **Completed**. Effort is active engineering time, excluding waiting for owner participation and defect-driven surprises. The percentage at the bottom weights the remaining-work midpoint estimates; it does not recalculate past completed firmware work.

| ID | Status | Completed deliverables and tests | Commits / remote sync | Physical work and deviations |
| --- | --- | --- | --- | --- |
| GCU-01 | Completed | Authoritative ten-chunk roadmap and read-only two-fork checkpoint gate. Seven real-Git fixtures passed, including clean acceptance and dirty/unpushed/extra-branch/wrong-default/tracked-private rejection; Python compile and `git diff --check` passed. Full gate verified both private bundles and 2,480 recovery-kit files. | Device implementation `660deee4cb8e2b2846c79c45963aba2f058cabdc`; library unchanged `26992edc5e3ca0898017fba7da9ec44fce32dbea`. Canonical origins synchronized; closure is the device branch tip. | No physical validation applies. No firmware or app code changed; previously passing target, Swift and HHL suites were not repeated. |
| GCU-02 | Not started | — | — | Physical bond durability later. |
| GCU-03 | Not started | — | — | Two-console behavior later. |
| GCU-04 | Not started | — | — | ROM recovery execution later. |
| GCU-05 | Not started | — | — | Sleep/wake and current measurements later. |
| GCU-06 | Not started | — | — | LED, automation and power tests later. |
| GCU-07 | Not started | — | — | BLE security interoperability later. |
| GCU-08 | Not started | — | — | Live iPhone/Mac testing later. |
| GCU-09 | Not started | — | — | Original-ESP32 RF evidence may block. |
| GCU-10 | Not started | — | — | Authorized integrated installation and acceptance later. |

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

At creation, the new sequential roadmap was **0% completed**. With GCU-01 closed, it is about **1% completed**, using the midpoint effort share of completed chunks over all ten midpoint estimates. This measures the *remaining roadmap*, not the already working installed controller. Update the ledger and percentage after every chunk rather than treating ten chunks as ten equal units.

To begin the next chunk after GCU-01 is closed, the owner can submit: `Execute GCU-02 only from docs/development-roadmap.md in ~/git/gc-ultimate-v1. Apply its tests and repository hygiene gate, commit and push qualified work, update the ledger, then pause before GCU-03. Do not flash without my separate authorization.`
