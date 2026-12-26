# Enhancement architecture and acceptance gates

## Existing HOJA capabilities to extend

The library already implements four power-safe settings profiles (records 1–4), manufacturer WebUSB configuration, calibration and remapping, RGB animation and status overlays, and shutdown, pairing and tournament macros. FLOSS already offers an explicitly opened BLE configuration beacon using a six-button code and persistent app tokens; it transports the existing 64-byte configuration packets and has staged update messages. This bearer-token path is compatible with manufacturer clients but does not require an encrypted LE link. New applications can reuse it for manufacturer operations while sensitive vendor controls need the separately qualified secure path described in [BLE configuration security](ble-config-security.md). Do not expose Classic link keys or native pairing keys in configuration replies.

The RP2040 enhancement record store currently uses IDs 0 for global settings, 1–4 for profiles, 5 for the separate multi-host database, 6 for the native Switch 2 bond, 7 for radio storage, 8 for optional RGB rules, 9 for optional turbo, and 10 for optional face sequences. IDs 5–7 are pinned so saved keys do not move when the record count grows. HHL blocks remain unchanged, and older firmware can ignore new IDs. An older firmware write may reclaim optional records, so preserve their private backups when rolling back. Record writes are power-safe at sector granularity; multi-processor firmware installation is not atomic and must use a compatibility manifest and a recovery order.

## Work boundaries

1. **Host management:** Store up to four confirmed hosts, Classic link keys, console type, wake strategy, priority, and profile association in ID 5. Unknown console type must remain unknown. Select a known host explicitly or by a deterministic preference; attempt no console-specific wake without a confirmed matching identity. Keep the existing Classic pair fields as the authoritative HHL legacy slot. Do not try to mirror every selection into that slot: its write is deferred and cannot be atomic with ID 5. Validate migration, forget and interrupted writes before connecting the [attempt planner](host-selection.md) to live Bluetooth.
2. **Radio wake:** Preserve the current Switch 2 own-identity advertisement and Classic handoff. Switch 1 needs its distinct BR/EDR wake sequence; prototype it in an isolated ESP32 build with the exact installed radio revision, then integrate only after recovery and physical qualification. Never infer Switch 1 or 2 from an address prefix.
3. **Lighting:** Add a bounded event/rule evaluator above the existing RGB animations and status indications. Keep safety, pairing and firmware-update indications higher priority than user rules. Reuse the current DMA LED driver and task cadence; no per-input allocation or blocking LED work.
4. **Configuration:** Reuse the HHL BLE bearer-token transport and existing HHL/WebUSB blocks for compatibility. Keep versioned vendor commands isolated and qualify an encrypted, owner-authenticated path before enabling sensitive writes or wireless firmware updates. A shared Swift transport/model library serves iPhone and macOS SwiftUI applications. The Mac app may invoke the separately packaged recovery-aware installer; the apps must never be the only recovery path.
5. **Updates:** Build on the existing staged RP2040 update and standalone ESP32 ROM recovery utilities. The unified installer validates both images, hardware revision, compatibility matrix, signatures or checksums, calibration backup and recovery availability before prompting for an authorized write. It confirms each processor and settings afterward. Wireless updates remain a separate security and recovery gate.
6. **Input features:** Reuse the mapper, profiles and existing macro scheduler. Turbo and programmable macros must have bounded duration, immediate cancellation on disconnect/profile switch, and a profile with automated input disabled.

## Acceptance criteria

| Area | Evidence required before an enhancement release |
| --- | --- |
| Recovery | Exact packaged offline kit verifies; both ROM paths remain independently usable; interrupted writes and original-pair restoration are exercised. |
| Switch 2 | Controlled off → wake → Classic gameplay trials across short and long sleep; no loss of native bond or HHL settings. Compare with installed `1798120004`, including misses and time to screen/menu. |
| Multi-host | Version migration, duplicate/invalid key rejection, failed-write retention, manual override, unknown host behavior, power-cycle persistence and cross-console physical trials. |
| Performance | Measure physical input-to-report min/median/P95/P99/max, missed reports and report freshness in each supported mode under the same conditions as the installed baseline. No material P95/P99 regression or calibration change. |
| Battery and power | Charging/source indications and low-battery safety remain correct; measure standby/ship current and complete a discharge curve. Keep existing protection thresholds. |
| RGB | Priority and rule transitions pass host tests; measure LED current and input-latency impact under worst-case effects. |
| Configuration and updates | HHL application operations remain functional; new BLE service enforces activation/authentication, preserves secrets, and survives interrupted settings and firmware operations. |

Offline models qualify logic and packaging; they do not establish RF reliability, physical power draw, actual input latency or full manufacturer interoperability.
