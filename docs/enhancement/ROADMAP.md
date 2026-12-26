# GCU-R4K enhancement continuation roadmap

**Historical checkpoint:** the authoritative sequential chunk plan and live execution ledger is now [docs/development-roadmap.md](../development-roadmap.md). This file records the earlier pre-chunk resume state.

This is the canonical resume index for the paused enhancement Goal. The installed, physically working RP2040 `1798120004` and ESP32 `0xB005` pair is the protected baseline. The source on `gcu-v1-enhancements` contains additional opt-in work; a successful build is **not** deployment approval. Do not flash either processor without fresh owner authorization.

The detailed evidence and historical decisions remain in [backlog.md](backlog.md), [qualification-matrix.md](qualification-matrix.md), and the linked topic reports. The personal device and library forks each use `gcu-v1-enhancements` as their canonical development branch. The device repository pins the library submodule commit. Owner-only recovery images, calibration, pairing information, tools, and branch archives stay under ignored `GCU-R4K-Local/`.

## State at this checkpoint

| Workstream | State | Qualification boundary |
| --- | --- | --- |
| Switch 2 wake, battery, charging, legacy gameplay | Completed in protected installed pair | Previously physically exercised; keep exact installed images and recovery package intact. New source options have offline tests only. |
| Pairing database, host selection and profile handoff | Partially implemented, opt-in | Production-handler simulation and target build; multi-host pairing, callback ordering and physical selection remain open. |
| RGB rules, turbo and face sequences | Partially implemented, opt-in | Host sanitizer, persistence and report-format tests; power, timing and manufacturer coexistence need physical checks. |
| Unified installer and independent recovery | Partially implemented | Read-only planning, integrity and fault tests exist; future `hosts-v1` installation is blocked pending private backup/restore and physical ROM qualification. |
| Shared Swift configuration library and Mac/iPhone apps | Partially implemented | Both apps compile and shared tests pass; iPhone app is unsigned. Secure authenticated BLE mode is not linked, and live BLE app use is unverified. |
| Manufacturer HHL configuration compatibility | Offline qualified for tested commands | Actual HHL web app drives a production-handler virtual controller. Physical browser/controller regression is still required. |
| Performance | Partial characterization | Source/cycle and modeled scheduling results exist; physical input-to-report latency, radio timing and power are unmeasured. |
| Switch 1 wake | Research and isolated experiments only | No integrated RF wake backend or physical evidence. Never advertise as supported. |
| Secure BLE configuration and wireless update | Isolated security components only | No authenticated GATT service or safe wireless update path; keep disabled. |

## Known limits and defects

* The protected installed firmware should not be replaced merely because optional source compiles. New wake, host, RGB, automation, BLE and installer paths still need controlled physical qualification.
* The original ESP32 bridge does not expose the direct Classic controller operations used in a public Switch 1 wake demonstration. Controller-only and hybrid-stack approaches remain experiments; their RF behavior is unknown.
* Physical dual-console identity, host bonding durability, powered standby current, and input latency have no sufficient board measurements. Do not infer them from simulation.
* A future pair declaring `hosts-v1` is deliberately rejected by the installer until private host-record backup and restoration are proven. The current recovery route may require internal buttons.
* Optional BLE configuration token exchange is not encrypted. Do not enable sensitive remote edits or wireless updating until the separate authenticated transport is implemented and tested.

## Resume order and estimated active engineering effort

These are rough focused engineering ranges, excluding waiting for hardware participation and defect-driven rework.

| Priority | Task and dependency | Estimate |
| --- | --- | --- |
| 1 | Reconfirm protected images, branch and package hashes; review the latest qualification receipts and dirty state before rerunning tests. | 1–3 h |
| 2 | Finish whole-HAL host callback and bond persistence fault qualification; resolve only reproduced defects. Requires current host selection source. | 2–5 d |
| 3 | Qualify private `hosts-v1` ROM backup/restore and exact future-pair installer flow, then test interruption and recovery. Requires owner hardware for final ROM checks. | 3–7 d plus physical session |
| 4 | Physically test multi-host selection, Switch 2 sleep/wake, manufacturer HHL app, RGB, automation and input timing under a controlled authorized deployment. Requires tasks 2–3 and fresh deployment consent. | 2–5 d plus defect time |
| 5 | Continue isolated Switch 1 radio experiments only when ROM/feature evidence or owner-approved SRAM diagnostics can discriminate an approach. Do not change the protected Switch 2 path. | 3–10 d, uncertain |
| 6 | Implement authenticated, explicitly activated BLE configuration mode; then qualify Mac/iPhone interoperability before enabling sensitive settings. | 1–3 wk |
| 7 | Complete physical performance/current measurements, signed app distribution, optional editor coverage, and final release/recovery qualification. | 1–3 wk |

## Exact resumption procedure

1. From the device repository, run `git switch gcu-v1-enhancements`, `git fetch origin`, `git status --short --branch`, and `git submodule status`. Confirm the library checkout is on its pinned `gcu-v1-enhancements` commit and is clean. Inspect this roadmap and the detailed backlog for new evidence.
2. Verify the ignored owner recovery kit with `GCU-R4K-Local/GCU-R4K-Recovery/runtime/bin/python3.13 -E -s -B GCU-R4K-Local/GCU-R4K-Recovery/tools/launch.py --verify-only`. Verify the private branch archives using `git bundle verify` before deleting or rebuilding anything.
3. Choose the first unresolved task above. Use isolated build directories under `.git/qualification/`; preserve `1798120004 / 0xB005` and keep speculative features off by default. Run only tests affected by a change, followed by an integrated target build and the actual HHL virtual-app suite when interface behavior changes.
4. Commit library changes first, update the device submodule pointer, commit device changes, and push each canonical branch to its own personal `origin`. Never push private calibration, pairing records or recovery materials; never push to manufacturer `upstream`.
5. For physical testing or persistent firmware writes, check the precise image pair, recovery plan and owner authorization anew. Log physical outcomes separately from offline results.
