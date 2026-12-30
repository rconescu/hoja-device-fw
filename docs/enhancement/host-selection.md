# Multi-console selection without changing the HHL pair record

## Joined Auto and HAL sweep qualification

`test-autodetect-host-route.sh` now extracts the production HHL Auto mode
planner and the production RP2040 HAL sweep/timeout functions into one
ASan/UBSan fixture. A two-entry Switch plan pages the HHL pair, then the
secondary saved host; only after both fail does Auto offer Wii. A sole
secondary host can complete Auto successfully. A stalled HID disconnect
reaches the bounded cancellation limit without paging the secondary, then
offers Wii. The existing separate HAL routing fixture also passes through
`test-host-route.sh`. The test substitutes radio state, timers and flash
records, so it does not execute the full RP2040 firmware or demonstrate RF
timing, exact bond durability, or console acceptance. No firmware source or
installed image changed.

## Optional HHL Auto-mode Switch slot continuation

HHL Auto mode checks one saved host per mode before calling that mode. The
optional multi-host database previously allowed the HAL to sweep secondary
Switch hosts only outside this Auto call. If the HHL Switch pair was absent,
Auto also skipped the Switch mode even when a valid secondary host was saved.
The guarded HAL path now advertises a usable secondary route to Auto, sweeps
its bounded Switch attempts during Auto's Switch turn, and reports failure to
Auto only after those attempts end. Auto can then advance to its unchanged
Wii/Steam order. A manual override remains a single exact-host attempt.
When automatic sweeping is disabled, an unselected secondary record does not
make Auto claim a Switch host.

The source-extracted production routing harness first failed on the
secondary-only Auto case and now passes under ASan/UBSan. An answered ACL
whose HID channels stall now cancels that page and leaves the remaining hosts
eligible; the preceding ACL answer timer is stopped before the next page.
The pinned FLOSS
callback simulator passes its Auto-success case and the patched FLOSS
connection suites pass. Ordinary, combined optional and manual-only RP2040
target builds pass. Two clean combined optional builds at source date
`1798360009` produced identical UF2 SHA-256
`4a930345196a60d2e39fd6c0388b7740317af20e9c045805237cf628d3d48774`
(474,236 B FLASH, 137,468 B RAM). These are source and simulated-radio
results. Actual Switch host handoff, Auto mode progression and radio timing
still require a separately authorized installation and physical tests. The
installed firmware was not changed.

A second source-extracted sanitizer harness joins production HHL
`_wireless_plan` / `_order_step` / `autodetect_bt_call_result` to the HAL
`transport_bt_host_paired` decision and ID 5 loader. It passes secondary-only
Switch startup, failure progression through Wii and Steam, successful Switch
completion, manual selection, invalid-record fallback, disabled Switch order
and no-host fallback. A saved Wii-first order remains ahead of secondary
Switch hosts. The pre-fix HAL fails the secondary-only assertion.
This checks mode ordering, not RP2040 task timing or RF behavior.

Any future multi-host release must also pass the Switch 2 Change Grip/Order
disconnect check. The installed controller has been observed to reclaim
player 1 after that menu disconnects controllers. The separate default-off
E14 shutdown candidate has only modeled evidence, so Auto-mode paging is not
physical acceptance of that behavior. See [E14 qualification](../qualification/change-grip-order.md).

The protected installed `1798360006 / 0xB005` pair still uses HHL's single Switch host MAC and Classic link key. The optional ID 5 database is separate and cannot replace those bytes in the manufacturer settings block. HHL's `settings_commit_blocks()` schedules a later profile-store write, while `console_hosts_save()` writes ID 5 immediately. A scheme that changes both records as one selection is not atomic across power loss.

The connection planner therefore treats HHL's saved pair as authoritative for the legacy slot and does not write it when choosing a secondary console. In automatic mode it attempts that slot first, then distinct database hosts in priority order. A manual override returns exactly one database host; it does not silently fall back. If a manufacturer re-pair changes a key for the same MAC, the planner drops stale database metadata and its wake permission. If the HHL slot contains a MAC with a damaged key, no database key for that MAC is resurrected. An absent or invalid ID 5 record leaves the existing HHL connection path available. Console type and wake remain unknown until an explicit evidence source confirms them.

The pure planner is compiled from production `console_hosts.c` and passes ASan/UBSan cases for HHL/database key agreement, changed key, damaged key, missing database, deterministic priority, manual override and no inferred wake. Optional manual and automatic FLOSS paths now use this plan. The installed firmware has all enhancement flags off and still uses one HHL Switch pair. No secondary host has been physically paired or attempted.

With `GCU_HOST_CAPTURE=ON`, the compiled GCU-R4K target links. The stateful virtual-controller test runs the actual `settings.c`, `profiles.c`, `console_hosts.c`, WebUSB dispatcher and flash-record implementation; it covers a power cut between HHL and ID 5 writes, a torn ID 5 write, complete capture and reboot. The exact official HHL app at revision `811c6e0` then completed 21 checks against this enhanced production-handler virtual controller, including all 17 settings/static blocks, profile edits, stick/trigger/IMU calibration, backup/restore, torn records and 64 saves across record-pool wrap. These are browser-to-virtual-controller tests, not a physical app connection or RF result.

## Live integration gate

1. The opt-in `GCU_HOST_CAPTURE=ON` path queues a completed Classic pairing from the existing USB/HCI callback. `profiles_task` writes the HHL global settings first, then captures the MAC and key into ID 5 on a later task tick. A new record has unknown console type and no wake permission. The production settings/record code ran in the stateful virtual flash harness: power loss after the HHL write left the HHL pair usable with no ID 5 record; a torn ID 5 write left the HHL pair usable; a complete capture persisted across a simulated reboot. A failed HHL global write did not start ID 5 capture. No pairing callback performs the optional ID 5 flash write. Read-only `0xB1` index `0xFE` reports the volatile capture result (idle, queued, saved, failed, HHL-save-failed or storage-unavailable), without a key. The virtual harness and Swift decoder tested these statuses. This diagnostic is not durable across a reboot and needs physical USB/BLE confirmation before rollout.
2. The opt-in `GCU_HOST_FORGET_SYNC=ON` path removes a matching usable ID 5 key before the HHL `FORGET_HOST` command removes the radio bond and manufacturer slot. A failed ID 5 write returns failure before touching either legacy component. Missing/corrupt ID 5 data cannot be used by this firmware and leaves the HHL command available. ASan/UBSan cases cover missing, corrupt, absent, failed and successful ID 5 removals; the target links. Full callback-level power-loss ordering and physical HHL app behavior remain open.
3. Page one host at a time with a bounded timeout, no duplicate MAC/key attempt and no fallback from an explicit manual override. Confirm the connected address before applying an associated profile.
4. Gate Switch 2 wake on matching native bond, matching Classic host/key and confirmed console type. A Switch 1 host cannot trigger the Switch 2 advertisement. Keep the current single-host wake path available while the multi-host feature is off.
5. Qualify HHL reads, writes, calibration, pairing and forget after enabling the feature; compare power-cycle and failed-update behavior. HHL will continue to show its legacy pair, while the new app exposes secondary slots. Do not claim that HHL can edit secondary slots.

Other callback and task interactions can still be source-tested before an
experimental deployment. Physical multi-console and wake trials remain
required; source tests cannot establish radio behavior.

The production `transport_bt_forget_host` callback now has an extracted-body
sanitizer test with a virtual durable ID 5 record. The test exposed that a
patched FLOSS bond-delete storage error was ignored while the manufacturer
Switch address/key were still cleared. Library `d6d0d5f` stops before that
clear on an error other than `FLOSS_ERR_NOT_FOUND`; retry remains possible.
Six callback cases pass, including ID 5 write failure, bond deletion failure
and retry, absent/corrupt ID 5 and unsupported format. This qualifies the
local ordering, not flash persistence on the physical controller or a live
HHL browser Forget Host transaction.

## Optional owner controls (source-only)

`GCU_HOST_CONTROL=ON` enables versioned command `0xB2` on the existing configuration transport. `SELECT` chooses an ID 5 slot or `0xFF` automatic; `CONFIRM` records an explicit owner choice of Switch 1 or Switch 2 and a matching or disabled wake strategy; `PROFILE` associates one of the four existing HHL profiles. A five-byte acknowledgement follows the deferred ID 5 write. Busy requests are rejected and failed writes retain the durable record. The command neither changes HHL's legacy pair nor changes the live reconnect or wake path.

Manual `SELECT` now requires the six-byte expected host address after its slot index. The queued production task rejects an unguarded manual command or a slot that changed before execution; the four-byte automatic command remains valid. The shared Swift client emits the guarded form and, after acknowledgement, checks two selection headers and two selected-row addresses. It then refreshes the whole host list so a later edit uses the new selection state. This closes a stale-slot path where the app could select a different console after a pairing edit. The optional command is not present in the installed `1798120004` baseline, and manufacturer configuration blocks are unchanged. The sanitizer and ThreadSanitizer C suites pass 2/2 each, including a queued slot replacement; the production-handler virtual flash flow passes failed-write/reboot cases, and the unchanged official HHL app passes 21 browser-to-virtual-controller checks. The 54 Swift tests pass with one existing owner-local package test skipped; both release app products compile. Two isolated GCU target builds with the same source date `1798245795` have identical UF2 SHA-256 `4310b46dc2b002e65d3948df0bc913be1fa7e0e176fe17dd9ffda6b128d0b2e6`, using 446,436 bytes FLASH and 133,048 bytes RAM. These are opt-in source builds, not installed firmware or a physical BLE selection test.

The native apps expose `SELECT` and owner classification. A user must first read the full saved host list, then explicitly choose a slot and console type. The app never infers console type from a radio address. Classification is sent with the six-byte address read for that slot; the firmware rejects a changed address with status 5 before saving. A new `CLEAR_CONFIRM` operation reverses an owner classification without deleting the bond, profile or selection. Both paths leave wake disabled. The client requires the queued write acknowledgement and two matching row readbacks, including the address and unchanged surrounding fields. Nonzero wake writes remain unavailable in the app pending separate recovery and physical wake qualification. A guarded `PROFILE` association is now available in the app after reading hosts and HHL profiles; it binds the write to the selected slot address and requires a deferred acknowledgement plus two matching row readbacks. The legacy six-byte `CONFIRM` command remains accepted for existing tools; the native app uses only its guarded twelve-byte form. `CLEAR_CONFIRM` requires a guarded ten-byte form. This source-only app path passed a transaction test, production-handler virtual flash with failed-write retention and reboot, sanitizer/concurrency tests, and Mac/iPhone compilation. No physical BLE or multi-host trial has run. The installed firmware does not include the `0xB2` extension.

The production-handler virtual controller verified queued acknowledgement, busy handling, selection, confirmation, profile association, rejected versions, failed-write retention and reboot persistence. The earlier target firmware linked with this option (flash 439,204 / 978,944 bytes; RAM 133,020 / 262,144 bytes), and the official HHL app passed its 21 browser-to-virtual-controller checks. The native app now offers guarded selection and owner classification, with readback verification. Physical multi-console operation is untested.

An address-guarded `0xB2` operation 5 now edits one saved host's automatic retry priority, `0`–`3`. The legacy HHL pair remains the first automatic attempt; priorities order only the other saved hosts, with slot order breaking ties. The task checks the saved address before writing ID 5 and leaves pairing keys, classification, wake and profiles unchanged. The native Mac/iPhone editor requires an acknowledgement and two complete matching row readbacks. ASan/UBSan control tests, production WebUSB/settings/flash virtual failed-write/reboot cases, five shared Swift host tests, both release app builds and the unchanged official HHL browser app's 21 virtual checks pass. Two minimal host-control target builds match at UF2 SHA-256 `6d41c246193a96f61833dbb515fec959685f683d5f212173c97e5ee769674cab` (430,828 B FLASH; 130,984 B RAM). An all-option power-on-wake build links at UF2 SHA-256 `83e2aa395fc51291ec1c29094d380a431db32f6b8155d771306a910e87a97922` (458,484 B FLASH; 136,856 B RAM). These are source-only binaries; actual retry order and authenticated app exchange remain unverified.

## Manufacturer slot guard

The optional `GCU_HOST_SLOT_GUARD=ON` path protects HHL's single legacy Switch pair. With a valid ID 5 database and an existing HHL address, an ordinary background pairing or connection for a different Classic address cannot replace that address or its key. A same-address key renewal and explicit pairing mode remain allowed. Missing or invalid ID 5 storage retains the manufacturer behavior; a blank HHL slot can still acquire its first pair. The initially narrower exact-secondary-bond guard and its target build remain historical evidence; the current policy also covers unknown and changed-key inbound hosts. No callback-level or physical pairing trial has yet qualified this policy.

`GCU_HOST_MANUAL=ON` is a separate source-only option that requires the slot guard and owner controls. A persisted manual choice pages exactly the selected Classic host using its saved key; a stale choice does not silently fall back to another console. With `GCU_HOST_AUTO=OFF`, automatic selection retains the established HHL pair path. Connecting a known secondary bond leaves the HHL host address intact. The Switch 2 power-on wake hook suppresses the legacy host's wake advertisement when a different manual host is selected, and requires a confirmed Switch 2 wake strategy for a manually selected matching host. Changing selection takes effect on the next connection, not mid-session. This does not provide secondary Switch 2 native wake or Switch 1 wake. The RP2040 target build and pure planner/guard tests are offline evidence only; no manual host has been physically paged.

FLOSS currently sets a 5.12-second HCI page timeout and internally retries three times with a one-second backoff before notifying the application of a failed HID reconnect. A naive attempt per saved host could therefore take tens of seconds per host. The optional `GCU_HOST_AUTO=ON` path now bounds each fresh Switch-mode startup attempt to seven seconds, cancels its pending FLOSS page/retries, waits for HID to become idle, and then tries the next distinct saved host. If HID teardown remains busy for five seconds, the sweep stops rather than placing overlapping calls. This flag requires `GCU_HOST_MANUAL=ON`, which in turn requires the exact-bond HHL slot guard and owner controls. All these flags remain off by default.

The sweep runs only on explicit Switch-mode connection startup or resume after the configuration app releases the radio. Existing HOJA Auto mode retains its own cross-platform call sequence. A connected host becomes the sole reconnect target during the 30-second Switch link-loss grace, with its radio bond and saved key checked before reuse. The sweep never switches to another console during sleep. Exhausting all candidates leaves Classic discoverable as before; a manual override still tries only its chosen host. The wake advertisement, associated profile application and native Switch 1 wake are separate open tasks. No secondary host has been physically connected under this option.

An opt-in native-standby path now also checks that the stored native Switch 2
enrollment belongs to the current HHL Classic host. When multi-host manual
selection is enabled, it checks the selected host and the last connected
Classic address and radio bond key against that legacy pair. A different
console, changed key or missing bond suppresses native standby rather than
sending the Switch 2 wake advertisement to the wrong console. An automatic
startup with no prior gameplay link may still use the legacy pair. The pure
policy passed address/key, manual, automatic, missing and changed-bond cases
under ASan/UBSan. A combined RP2040 target with native wake, host manual/auto,
host profile and reconnect grace enabled linked twice in isolated build
directories at source date `1798120026`, producing byte-identical UF2 files
(447,180 B FLASH, 133,052 B RAM; UF2 SHA-256
`94b47ccfaa7046c7eb7353cc3b2678574ab838e368735e6462b37d68f7e5d7a3`).
This is source qualification only. It does not establish that native standby
or secondary-host wake works on hardware. The installed `1798120004` image
and its five-second power-on wake are unchanged.

The separate `GCU_HOST_PROFILE=ON` source option associates the existing four HHL profiles with an exact saved Classic bond that has an explicitly confirmed console type. The connection callback only queues a profile; `profiles_task` applies it. A disconnect or newer connection invalidates an older request before application. Missing, changed-key, unconfirmed and non-Switch hosts return to the durable manual HHL profile rather than inheriting another host's automation. The option requires the exact-bond slot guard and is off by default. The pure bond matcher passed host tests, and a stateful virtual-flash harness passed queue, cancellation, replacement, invalid-profile, power-cut, failed-write and task-application tests. Automatic selection is volatile and does not rewrite the global active profile; a clean profile handoff writes no flash sector. Unsaved edits to the profile being left are still stored first. A 20,000-request two-thread queue stress passed ThreadSanitizer. The unchanged official HHL browser app passed all 21 virtual-controller checks with host-profile, RGB and turbo options enabled after the refinement. Two clean combined RP2040 target builds at source date `1798120022` produced byte-identical UF2 SHA-256 `422bf8a64ab480d9b86608632f1f064bfe3ec3c005c587aa16674d61ed77f2c2` (450,444 B flash, 133,456 B RAM). This is offline evidence; no secondary host has been physically paired under this option. Physical multi-host timing/current and console-specific profile behavior remain unverified.

The project-local `run-floss-host-sweep.sh` links the exact FLOSS submodule into its deterministic radio simulator. It canceled an absent first host after its initial 5.12-second page timeout and called a different host without a stray failed callback. The complete 11-suite FLOSS non-performance test set passed. Two clean combined RP2040 builds with `GCU_HOST_AUTO=ON` and all current experimental options produced byte-identical UF2 files (SHA-256 `a2a6600962c2cc40fd095aeea1a057081e11e03854cda229974fa81accffe2ef`), using 444,524 / 978,944 flash bytes and 133,220 / 262,144 RAM bytes. These tests exercise FLOSS cancellation and target compilation; the whole RP2040 HAL callback schedule and actual ESP32 HCI bridge are not emulated. Physical multi-host, HHL and radio timing qualification remain required before this option can enter a deployment image.

A source audit found that the pinned FLOSS `floss_gap_bond_add` returns `FLOSS_OK` even if its internal bond-record flash write fails; it logs that write failure but keeps the key in RAM. The GCU's HHL Switch record or optional host database remains the independent source for reinjecting a saved key at startup. The RP2040 auto, manual and legacy Switch page paths now re-read FLOSS's exact in-memory bond after an add and page only when its key matches the requested host. This prevents a reported add success from being mistaken for a usable RAM key. It does **not** prove that FLOSS's own bond store persisted, nor does it change the upstream FLOSS submodule. Physical reboot/pairing tests and injected FLOSS storage-failure tests are still needed. Two isolated auto/manual target builds matched at UF2 SHA-256 `2806caf4beecec5b5b89fe52e1330902f5f843ab7513e22577f164fca03b8969`; the default-flags source build passed with UF2 SHA-256 `31e0690250a12471fe541374fca498a304dd986b89ebab604cdd2f60be2e4e`. All outputs are source-only, not deployment candidates.

The source-only reconnect path now resolves the last host from the **actual connected Classic address and stored bond key** on every Switch HID connection, including an inbound connection that arrived during a different host's page. A changed, unknown or manually disallowed bond clears the previous host and disables link-loss grace instead of paging the wrong console. An ordinary manufacturer legacy bond remains eligible when no optional database exists. A temporary configuration beacon during gameplay no longer discards that verified reconnect host. The matcher uses the same attempt plan as manual/automatic routing, so a manual selection cannot inherit another host. ASan/UBSan host cases cover legacy, secondary, changed-key, unknown-address, missing database and manual-selection paths; the concurrent host-control test also passes. Two opt-in target builds at source date `1798235000` match at UF2 SHA-256 `28dd36fa1c0af0f32b4a8988e529ac40358c10b368c0ede07a85d7cc43750c5c`, with 458,172 B FLASH and 136,856 B RAM. This is a source and link qualification; real HID callback ordering, bond availability at connection time, reconnection timing and cross-console behavior still require hardware evidence. The protected installed pair is unchanged.

The pairing-complete and HID-connected callbacks now share an opt-in manufacturer-slot policy. With a valid ID 5 database and an existing HHL Switch address, a background event for a **different** Classic host cannot replace HHL's legacy Switch address or link key. The same host may renew its key; explicit Switch pairing mode may establish a new HHL host. If the optional database is absent or invalid, the original manufacturer behavior is retained. An unknown inbound host may establish a temporary HID session, but it is neither persisted into the HHL slot nor eligible for exact-bond link-loss grace. The policy passed sanitizer-backed legacy, unknown, explicit-pairing, blank-slot and absent-database cases. Two all-option RP2040 builds at source date `1798235000` matched at UF2 SHA-256 `64c6715550ae4c83aed40155c250f7d24e7683667ee5fc94fa0143f2eeb82a33` (458,460 B FLASH; 136,856 B RAM); the same source also built with all optional host flags disabled. Callback timing and real pairing/re-pairing behavior remain physically unverified.

The manual-enabled target build used 441,100 / 978,944 flash bytes and 133,020 / 262,144 RAM bytes. The build artifact remains in the ignored qualification directory and is not an installation candidate.

The queued `0xB2` control originally published its pending flag before filling the request fields. Because configuration callbacks and the settings task can run on different RP2040 cores, the task could consume a partial request. The queue now uses atomic idle, reserved, queued and processing states. A 20,000-request two-thread producer/consumer test passed with ThreadSanitizer and with ASan/UBSan; the production-handler virtual flash and target build also passed after the correction.

## First-report profile handoff

Source review found that the Bluetooth HID callback can queue a confirmed host's associated HHL profile and start its report timer before `profiles_task` has applied that profile. With `GCU_HOST_PROFILE=ON`, the report producer now holds a pending report until the task publishes the matching connection epoch as ready. It keeps the pending report flag set so the first transmitted input is freshly constructed after handoff. Disconnect cancels the epoch and releases the gate; a newer host cannot be released by the older host's result. The task publishes failure after exhausted storage retries or an unavailable profile record. The optional report producer now requests orderly shutdown on that terminal failure before constructing a report with the prior host's mapping. Turbo and face sequences are suppressed while a handoff is pending or failed. A later connection can retry after a terminal write failure. This does not establish physical connection latency; a failed handoff deliberately ends gameplay instead of sending a stale profile.

The production `profiles_task` and virtual flash passed 14 profile cases with ASan/UBSan and ThreadSanitizer, including disconnect, superseded host, no-op selection, failed writes and retry. Production turbo and sequence runtime tests passed three cases each with ASan/UBSan, including failure suppression. The pinned official HHL Gamepad Config app at `811c6e0` passed 21 browser-to-virtual-controller checks with host profile, RGB, turbo, face sequence, snapshot and restore options enabled. Two clean all-option power-on-wake RP2040 builds at source date `1798245000` produced identical UF2 SHA-256 `f3dff7eeb7dd69f878c606ee72e60b271dbea63ce67201958a8c1c9e18c6cad2` (459,284-byte application BIN). These are source-only artifacts in `.git/qualification/profile-handoff-final-a` and `profile-handoff-final-b`, not installed images. The installed `1798120004 / 0xB005` pair is unchanged. Physical first-report timing, configuration and console-specific mapping still require a separately authorized enhanced installation.

The production scheduler registers `profiles_task` through its task function pointer on core 1 at a 16 ms optional interval. `tests/gcu-qualification/bench-profile-handoff.sh` runs that scheduler with deterministic modeled input, flash, RGB and other task costs at a 15 ms report period. Across 1,000 queued handoffs it measured queue-to-profile-task delay of 1,237 / 16,236 / 28,243 / 28,249 / 28,249 microseconds (min / median / p95 / p99 / max). This is a scheduler fixture, not RP2040 cycle measurement, actual first-report latency or radio timing. It shows why physical connection-to-first-report measurements must include the optional task wait; no claim of a latency improvement follows from this source change.

The Classic pair-capture request and its read-only status now also cross the callback/task boundary through atomic fields. The task remains the only writer of the optional ID 5 record. The virtual power-cut, torn-record and reboot cases passed after this change; physical USB/HCI callback ordering is still unverified.

## GCU-03 routing and report qualification

The production automatic-start function previously bypassed a one-entry plan even when that entry was the **only secondary host** and HHL had no usable legacy pair. It now delegates to the legacy path only when the sole entry exactly equals HHL's MAC and key. Source-extracted production functions and the production host planner passed ASan/UBSan cases for secondary-only, HHL-first, manual override, future-version record, failed first page, bounded page cancellation, stuck teardown, and SInput/Wii reconnect. The prior function failed the secondary-only test as a negative control.

The production report function passed an ASan/UBSan handoff test: pending state generated no report; terminal failure requested shutdown without generating or transmitting the prior profile; ready state generated the first fresh report; a busy send regenerated current input on retry. The prior function failed the terminal-failure test as a negative control. A patched-FLOSS simulator compiled the full production GAP/HID connection callback bodies and checked a confirmed secondary's exact profile, changed HHL key rejection, and an inbound secondary during an outbound attempt. The production `profiles_task` virtual-flash suite passed 15 cases; host control, deferred capture, torn-write and reboot checks passed. The pinned official HHL application at `811c6e0` passed 21 operations against the production-handler virtual controller with the optional profile, RGB and input features enabled.

Two integrated opt-in GCU 1 builds at `SOURCE_DATE_EPOCH=1798250800` produced identical UF2 SHA-256 `1fedd4d9efd8f696728c3ffecb0b017d3b13bc2b431db2c3634332c74fe233e7` (461,060 B FLASH, 136,876 B RAM). The ordinary flag-off target built. These tests use production source with host shims and virtual flash; they do not execute the RP2040 target binary or ESP32 HCI hardware. Physical two-console pairing, automatic/manual paging, first-report timing, power-cycle persistence, configuration, and wake selection remain unverified. The installed `1798120004 / 0xB005` pair was not changed.

The optional host classification paths now share one evidence rule. Reapplying an owner wake preference for the same console type retains stronger USB or protocol evidence in both the direct task API and the queued `0xB2` command. A conflicting owner-level type is rejected when stronger evidence exists; `0xB2` replies with status 6 and does not write ID 5. The native client rejects that edit before sending it. The owner can explicitly clear the classification, retaining the bond and associated profile, and then classify the host again. This avoids silent evidence downgrade while allowing correction. The C host suites passed with ASan/UBSan, the production-handler virtual host-control flow and Swift transaction tests passed, and two clean combined RP2040 builds at source date `1798234173` produced identical UF2 SHA-256 `b13ff76331708fd8b8bb0648cc187ea9fa38cb35feaa899562f24b85087538d2` (455,980 B FLASH; 133,800 B RAM). This is source qualification only; no optional host feature was installed.

Profile association now accepts an eleven-byte guarded `0xB2` request containing the six-byte saved host address. A changed slot returns status 5 without writing; the legacy five-byte request remains accepted for existing experimental tooling. The native Mac and iPhone apps offer a guarded editor only after reading both the saved host list and the four HHL profiles. The editor checks the acknowledgement and two complete, matching host rows, including unchanged address, console type, wake strategy, priority and confirmation. It changes the association for a future confirmed host handoff; it does not switch the live profile. The 48-test Swift suite (one owner-local kit case skipped), both release app builds, C ASan/UBSan and ThreadSanitizer host suites, and production WebUSB/settings/flash virtual guarded-write/restart flow pass. Two clean combined target builds at source date `1798234173` produced identical UF2 SHA-256 `7237dcf4428467d3e7cbc220e0995a0c1c09d6c037aa3c9327bcf550020ee11d` (456,004 B FLASH; 133,800 B RAM). Physical authenticated BLE, HHL profile handoff and reconnect timing still require validation. The installed pair is unchanged.

The guarded classification and clear commands passed the actual production WebUSB/settings/flash virtual controller, including wrong-address rejection, failed-write retention and reboot persistence. The host C suites passed 2/2 under ASan/UBSan and 2/2 under ThreadSanitizer. All 28 shared Swift tests passed; both Mac and unsigned iPhone release app products compiled. The unchanged HHL browser app again passed 21 operations against the combined optional virtual controller. Two isolated RP2040 builds with the same feature flags and source date `1798120025` produced identical UF2 SHA-256 `d7b941ee39a49c14b32d2e9fa831bf3bbb454703c2e25ce9800d2ab355467363` (454,124 B flash, 133,792 B RAM). This artifact is source-only and is not installed or packaged for deployment. Physical authenticated BLE app behavior and a two-console trial remain unverified.

After both cross-core corrections, two clean builds with the same pinned source date and options produced byte-identical UF2 files (SHA-256 `33d3b115cfc5db90c9dd1b437adb79793b5fef8d1945716a2c9cc93597ce2253`). The combined source-only build used 441,356 / 978,944 flash bytes and 133,024 / 262,144 RAM bytes. This proves reproducibility of that offline configuration, not RF operation or release readiness.
