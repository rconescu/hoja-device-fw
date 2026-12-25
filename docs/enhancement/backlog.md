# Persistent enhancement backlog and blocker ledger

Status values: `done`, `active`, `queued`, `physical`, `blocked`. Each item remains open until its listed evidence exists. The installed `1798120004 / 0xB005` pair is protected.

| ID | Status | Work and evidence needed |
| --- | --- | --- |
| E01 | done | Pin installed source and verify exact installer/recovery hashes; see [baseline](baseline.md). |
| E02 | physical | Production Switch 2 wake radio code is separate from the SRAM diagnostic and passes host protocol/fault tests and target build; FLASH/RAM comparison is recorded in [wake refactor](wake-refactor.md). Physical wake, reconnect and manufacturer regression are needed before replacement. |
| E03 | active | Versioned ID 5 multi-host storage, explicit console confirmation, selection and key removal pass host sanitizers and target compilation. Re-pairing preserves owner profile and override. Optional read-only WebUSB `0xB1` metadata and Swift decoder build; the extension excludes link keys and leaves HHL blocks unchanged. A pure planner now keeps the HHL slot first in automatic mode and rejects stale keys; see [selection design](host-selection.md). Wire pairing capture, forget and runtime reconnection; test interrupted writes. The database and planner alone do not enable multi-host operation. |
| E04 | active | Deterministic manual/automatic attempt planning passes host sanitizers. Connect it to bounded FLOSS paging, confirmed console wake and profile association after the E03 storage/forget gates. |
| E05 | active | Optional versioned RGB record and background renderer pass sanitizer tests and RP2040 target build; the FLOSS pairing event now reaches the RGB task without LED work in the radio path. See [RGB rules](rgb-rules.md). Wire standby/update/fault and confirmed-console events, configuration UI, profile-change tests, timing and physical LED/power qualification. |
| E06 | active | Offline unified installer now uses exact pair/kit verification, fresh private backup, both ROM routes, per-processor consent, readback and stop-on-failure sequence; fault injection and exact local plan-only launcher pass. See [installer qualification](release-preflight.md). Physical adapter execution and complete restoration remain unverified; current route needs hidden buttons and is not closed-shell. |
| E07 | active | Shared Swift codec, twelve tests and CoreBluetooth/Keychain client; read-only macOS SwiftUI bundle builds and iOS executable cross-compiles. The client now reads existing HOJA profile names/active slot and optional GCU host metadata. See [native configuration](native-config.md). Package/sign iPhone app, add editors/USB installer integration, and qualify physical BLE interoperability. |
| E08 | queued | Add bounded turbo and programmable macros using existing mapper/profile scheduler; test cancellation and safe profile. |
| E09 | queued | Benchmark source and hardware input/USB/Bluetooth latency against the installed pair; optimize only measured bottlenecks. |
| E10 | active | Isolated Switch 1 packet preparation/tests and SRAM-only Classic HCI feature probe compile; see [research](switch1-wake-research.md). Next investigate exact ESP32 ROM/CSB hooks and build an isolated diagnostic/bridge protocol. RF acceptance later requires physical tests; current HCI bridge does not expose the required raw operations. |
| E11 | physical | Repeat installed Switch 2 wake trials, actual power/current measurement, multi-console tests and HHL app regression on hardware. No persistent write without separate approval. |
| E12 | queued | Unified release/recovery qualification, reproducible images, exact package tests and source review before asking for any deployment. |

The main blockers are unverified Switch 1 radio behavior on the installed ESP32 revision; no physical timing/current baseline; and no safe way to declare multi-console wake until a host identity is confirmed. These do not block storage, UI, RGB, update and test development.
