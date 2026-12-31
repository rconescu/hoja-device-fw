# Leviathan 1798534809 offline qualification — 2026-12-30

The protected installed pair remains RP2040 `1798534805` / ESP32 `0xB005`.
No controller firmware, pairing, calibration or settings were written for this
candidate. The owner has authorized a later installation subject to the
project's boot and recovery checks, and requests one coordinated console test
session when a release candidate is ready.

## Scope and evidence

- Library `5cddba6` dispatches the existing native-wake hook once when battery
  Auto selects Switch Bluetooth. Explicit mode selection still works. The
  native host/battery checks are unchanged; N64's initial detection remains.
  Root source revision for the firmware is `5a499500`.
- An all-option RP2040 build pins version `1798534809`, 9,000 ms wake window,
  early RGB and the opt-in Grip shutdown policy. It retains the existing ESP32
  `0xB005` image. The binary SHA-256 is
  `75baeaaa755df666b075a4d267b9ce7fde52c3a5a95d788bfc62224118a7eccb`;
  UF2 SHA-256 is
  `d9a9288589810257e1becf9dbc2dd8f97b64d7d35d86dd121bffc26c9993149f`.
  Linked flash is 494,348 / 978,944 bytes and static RAM is 137,684 / 262,144
  bytes. The closed-case recovery-entry symbol check passed.
  A second build in an external clean directory reproduced both exact SHA-256
  digests and the resource counts.
- The Power-only dispatch host test, sanitizer wake safety-gate test, Auto
  host-route test and linked UF2 wake simulation passed. The full-option UF2
  passed its compiled wake and Grip/reconnect callback simulations, including
  host close, timeout, stale handle, virtual-cable unplug, sleep and manual
  shutdown controls. These models do not prove console RF or real boot.
- The signed Apple Silicon Leviathan app `0.2.4` was rebuilt from clean source
  receipt `3266c6ff` outside the repository and installed in `/Applications`.
  Strict code-signature verification passed. The external Swift test run
  passed 61 Mac, 275 Core and 12 Apple tests, with seven hardware/owner-local
  opt-in skips and no failures. The old in-repository `.build` and five old
  `/Applications` app archives were removed; the independent recovery kit and
  private backups were preserved.
  Twenty older macOS app archives in retired local rehearsal packages were
  removed separately after recording their SHA-256 digests in the owner's
  local Leviathan Application Support directory. Those historical packages
  are no longer complete installable bundles; their source and test evidence
  remain available. The two current `4809` packages were regenerated with the
  new signed app.
- The owner-local [physical candidate](../../GCU-R4K-Local/Leviathan-Physical-Candidate-1798534809)
  and [unified read-only plan](../../GCU-R4K-Local/Leviathan-Integrated-Plan-1798534809)
  passed all package hashes, app archive signature/resource/arm64 checks,
  three-pair compatibility validation and 2,480 recovery-file checks. The
  unified package `SHA256SUMS` digest is
  `2e2f8efa0d639e0a7da110acbad187ecb165d3008508d7f051eb36e57d8b04ea`.

## Open gates

The updated source planner permits only a target-side first host-record
introduction on the RP2040-only `4805 → 4809` path. It requires the installer
to double-read the live private top area through BOOTSEL ROM, save it privately,
and reject an existing or torn ID 5 record before any write. The application
slot update verifies that the bootloader and complete private top area are
unchanged. Radio changes, reinstall and host-record rollback remain blocked.
The previously packaged installer still contains older tools and must be
regenerated and verified from this source before any installation. The
historical single-sector restoration trial and offline full-area fault tests
do not physically qualify complete private-area restoration. Successful boot
cannot be guaranteed by build or emulator tests. This candidate remains
uninstalled and **is not authorized for automatic execution**.

The production record-pool simulation now also covers introducing the first
ID 5 host record into a legacy pool holding settings, profiles and bonding
records. A torn first write leaves those records readable; a complete retry
preserves them. The owner-private pre-4805 ROM backup has no ID 5 header, but
that historical dump cannot establish the controller's current state. This
narrows the migration risk without qualifying a full private-area restore or
qualifying a downgrade after target-only settings have been used. A separate
schema-9 production allocator simulation shows that ID 5 survives ordinary
legacy settings writes, but newer ID 9/10 automation records can be reused by
that older schema. A fresh ROM dump and a reviewed recovery path remain
required before installation, and a downgrade must preserve those newer
records or restore the original private snapshot as applicable.

The source explanation for white-only startup is strong but still needs a
Power-only, repeated Switch 2 physical test. The brief red Grip cue is
consistent with remote-user termination, but its exact HID/GAP event has not
been retained across power-down. The enabled Grip policy is a controlled
candidate, not a physically proven fix. A single coordinated physical session
must cover repeated Power-only wake, automatic gameplay, ordinary sleep,
transient disconnect and Change Grip/Order before release acceptance. Switch 1,
Wii and Wii U checks are deferred until that session can be scheduled.
