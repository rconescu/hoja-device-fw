# Leviathan release feature checklist

Source checkpoint: device `ec97c232`, library `d6d0d5f` (2026-12-30).
Protected installed controller: RP2040 `1798534805`, ESP32 `0xB005`.
The integrated `1798534808` host-forget-corrected package is an offline source rehearsal,
**not authorized for installation**. In this table, *source* means compiled
optional code exists; it does not mean the installed firmware exposes it.
The [Mac application matrix](qualification/mac-app-capability-matrix.md)
separately records every application UI, protocol, read, edit, save, error,
automated-test and hardware-test row.

| Requirement | Firmware / protocol / Mac source | Offline qualification | Remaining release gate |
| --- | --- | --- | --- |
| Battery percentage, charging and external power | Battery telemetry and Mac diagnostics exist; original battery protection is retained | Previous stock/candidate simulations and Mac report parsing; no battery threshold edit | Physical charge/discharge accuracy and low-battery shutdown |
| Switch 2 power-on wake | Installed 4805 diagnostic and source wake path preserve yellow advertising and white reconnect cues | Wake callback emulation and repeatable full-option build | Repeated sleep/start evidence: 4805 has shown white-only failures; no permanent fix established |
| Wake-to-gameplay reconnect | Existing Classic reconnect and host path | Callback/host simulations | Repeated physical pairing and menu control, including failed wake path |
| Change Grip/Order | Installed volatile trace detects a disconnect; shutdown policy is not yet enabled | Trace/compatibility source tests | Capture precise console event and prove a targeted fix without sleep regression |
| Switch 1 wake | Research preserved, no installed or release implementation | Radio feasibility research only | Deferred until Switch 2 reliability; must not be called complete |
| Multi-console host selection and persistence | Optional B1/B2, host order and profile association; Mac guarded controls | Host-record, settings and simulated reconnect tests | Private host-record restore gate, physical console recognition and persistence |
| Two-second Power startup | Existing PMIC-controlled hold, source startup guard | Startup and virtual power-cycle tests | Measure actual hold timing; firmware cannot shorten a hardware latch |
| Last-used profile and startup shortcuts | Durable four-slot profile source, BA/2 Capture + Power/D-pad selectors and Mac editor | Virtual flash and guarded read/write tests | Physical startup precedence and power-cycle persistence |
| Plus/Minus programming | Optional on-controller remap, turbo and bounded macro editor with save/cancel lighting | Sanitized production gesture, recorder and persistence tests | Physical usability, reserved-chord and interrupted-save acceptance |
| Turbo and macros | Optional bounded B3/B5 engines and Mac editors; `GFM2` permits shared face/D-pad playback. Separate V5 source flag loads mode-specific digital/analog assignments for Wii, N64 and other modes at startup and accepts staged, validated B5/V5 writes. The Mac app reads and exports a device-bound V5 record without writing | Production sanitizer, V5 bank lifecycle/stack, staged-write fault injection, stateful V5 Mac read/export, HHL virtual session and target build tests | V5 Mac editor and restore workflow, physical timing, private-record recovery migration; V5 is not enabled in the frozen release |
| Output-reactive RGB | Optional post-mapping logical-transition engine, Mac controls | Production transport and fake-peer admission tests, sanitizer tests | Actual LED diffusion, current and input-timing measurement |
| RGB rules and requested-frame telemetry | Optional rule engine and read-only B9 frame; preview labeled simulated when absent | RGB codec, priority and state tests | Physical LED behavior, charging/battery precedence and Mac GUI readback |
| Automatic Mac detection | Installed 4805 advertises AUC1 and the native USB app auto-discovers the same compatible identity | Stateful attach tests and live read-only AUC1 setting decode | Cold no-A attach and wireless-running cable-attach trials |
| Software mode switching | Existing manufacturer USB command plus guarded Mac client and closed-case updater entry | Command allowlist and simulated re-enumeration | Physical mode transitions, legacy modes and safe return |
| Bluetooth configuration service | Optional authenticated BLE service; Mac client exists | Protocol and stateful virtual tests | Physical pairing, authentication and transport coexistence |
| Power management | GID2 disconnected battery ship timer; manual shutdown and protection preserved | Sanitized task/restart tests | Current draw and console sleep timing before powered standby can be specified |
| Input performance and report freshness | Scheduler/buffer corrections and optional automation engines | Link-map budget and targeted production benchmarks/tests | Input-edge-to-report and radio delivery timing on hardware |
| Manufacturer configuration | Compatible protocol identifiers preserved, native Mac editors and HHL WebUSB coexistence | Pinned official app completed 28 virtual production-handler checks with optional records | Physical HHL and Mac read/edit/save/restart round trip |
| Unified installation and rollback | Read-only three-pair 4805/4808/original compatibility package, owner kit and guarded source backend; Mac shows plan-only status. A new explicit same-pair reinstall plan covers both processors without enabling execution | Exact 55-file package checks, prior 217 installer tests, targeted reinstall tests and trusted Mac plan-runner check | Full private restore, mixed-pair recovery and interrupted physical update before enabling execution |
| Independent recovery | RP2040 BOOTSEL, ESP32 ROM and owner-local recovery kit retained | Earlier read-only ROM routes and one bounded private-sector restoration trial | Nonbooting application-independent restoration and exact mixed-pair recovery remain unproved |

The app's **89% UI** and **94% row-level QA** numbers count partial rows as
half, not end-to-end completion. No Mac GUI edit/save/restart lifecycle has
passed on the installed controller. Apple Development identities exist on the
Mac, but the local `Leviathan.app` build is ad hoc signed and not a notarized
distribution build. Distribution signing is a separate release gate.

The later `app-provenance` rehearsal retains the same firmware binary while
binding an updated Mac app to its own clean source revision. Its read-only
installer displays the host-record recovery blocker explicitly and its settings
export is labeled as nine blocks, not a full pairing backup. See the
[exact-package evidence](qualification/leviathan-unified-plan-20261230.md).
The subsequent 4808 rehearsal corrects a production HHL host-forget failure
path and preserves the 4807 package as an earlier checkpoint. Both are blocked
from installation by the same physical recovery gate.

The shortest release path is the [coordinated physical acceptance session](qualification/leviathan-release-acceptance.md): first collect the installed
4805 wake/Grip trace without another flash, then implement only the evidenced
reliability correction; verify private recovery before considering the source
rehearsal for installation. Offline feature extensions do not override those
gates.

Arbitrary per-mode macros remain a distinct incomplete release extension:
the opt-in V5 source implements a versioned private record, startup-only
player and staged USB/authenticated-BLE write protocol with CRC, session and
readback checks. It accepts N64/Wii output codes and retains legacy V1-V4
settings. A committed record activates after a normal reboot. The Mac app can
read and export a private, device-bound V5 snapshot but cannot edit or restore
it. Device-bound private-record recovery migration remains V4-only. The
frozen release does not enable V5; no V5 configuration has been written to the
physical controller. See [V5 offline qualification](qualification/leviathan-v5-config-offline.md).
