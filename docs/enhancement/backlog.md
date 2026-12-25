# Persistent enhancement backlog and blocker ledger

Status values: `done`, `active`, `queued`, `physical`, `blocked`. Each item remains open until its listed evidence exists. The installed `1798120004 / 0xB005` pair is protected.

| ID | Status | Work and evidence needed |
| --- | --- | --- |
| E01 | done | Pin installed source and verify exact installer/recovery hashes; see [baseline](baseline.md). |
| E02 | physical | Production Switch 2 wake radio code is separate from the SRAM diagnostic and passes host protocol/fault tests and target build; FLASH/RAM comparison is recorded in [wake refactor](wake-refactor.md). Physical wake, reconnect and manufacturer regression are needed before replacement. |
| E03 | active | Versioned ID 5 multi-host storage, explicit console confirmation, selection and key removal pass host sanitizers and target compilation. Wire pairing capture, forget and runtime reconnection atomically with the HHL compatibility view; test migration and failed-write boundaries. The storage API alone does not enable multi-host operation. |
| E04 | queued | Implement deterministic manual/automatic host selection, confirmed console type, host-specific wake and profile association. |
| E05 | queued | Build a versioned RGB rules engine on existing animation/status APIs with priority and timing tests. |
| E06 | active | Pair manifest and read-only unified preflight verify exact installed/original images, recovery and backups, and verify recovery code before importing it; add authorized dual-processor state machine and interruption tests using the existing recovery kit. |
| E07 | queued | Inspect existing BLE config protocol and security for Swift library; build native iPhone and macOS apps from the shared model. |
| E08 | queued | Add bounded turbo and programmable macros using existing mapper/profile scheduler; test cancellation and safe profile. |
| E09 | queued | Benchmark source and hardware input/USB/Bluetooth latency against the installed pair; optimize only measured bottlenecks. |
| E10 | active | Investigate and prototype Switch 1 raw BR/EDR wake in an isolated ESP32 build. Exact-revision radio acceptance will later require physical tests; the current HCI bridge does not expose the needed packets. |
| E11 | physical | Repeat installed Switch 2 wake trials, actual power/current measurement, multi-console tests and HHL app regression on hardware. No persistent write without separate approval. |
| E12 | queued | Unified release/recovery qualification, reproducible images, exact package tests and source review before asking for any deployment. |

The main blockers are unverified Switch 1 radio behavior on the installed ESP32 revision; no physical timing/current baseline; and no safe way to declare multi-console wake until a host identity is confirmed. These do not block storage, UI, RGB, update and test development.
