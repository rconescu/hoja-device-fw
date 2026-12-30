# Leviathan integrated release: coordinated physical acceptance

This is the current **test plan**, not permission to install. The connected
HandHeldLegend GC Ultimate V1 (GCU-R4K) was read on 2026-12-30 as RP2040
`1798534805`, ESP32 `0xB005`. It remains the protected installed diagnostic.
The full-option `1798534808` source image is uninstalled and not yet a
deployable release. Do not use a same-version default-feature image as its
substitute; compare the package's profile, SHA-256 digests and both revisions.

## Session A: installed diagnostic, no writing

The [2026-12-30 supervised observation](leviathan-session-a-20261230.md)
reproduced a white-only failed wake, ordinary gameplay reconnection, and a
red-blink Change Grip/Order reconnect. It also passed no-button Mac USB
enumeration and the read-only installed-pair/settings check. The later reset
comparison failed with a brief A hold, then succeeded once when A was held
through the boot-selection window. These findings do not close wake or Grip.
The A-hold sequence below documents diagnosis on installed 4805, not the
required normal startup behavior.

1. With no GCU cable, wake the Switch 2 using its console Power button. Start
   the GCU with A + Power and confirm menu control and the battery indicator.
2. Short-press console Power to sleep. Wait until the GCU Power LED is dark,
   then 30 seconds. Hold GCU A for one second; add GCU Power for four seconds;
   release Power and keep A held until the GCU first lights; release A. Observe
   for 25 seconds. Record LED colors in order, screen wake, time to first
   controller light, time to menu control, and whether control returns.
3. If successful, repeat step 2 once under the same conditions. If a wake
   fails while GCU blinks white, wake the console using console Power and note
   whether GCU connects within 20 seconds without restarting it.
4. Once GCU controls the awake menu, open Controllers → Change Grip/Order
   twice, ten seconds apart. Record each brief LED color and whether the GCU
   releases its slot or reclaims player 1. Then compare ordinary console sleep:
   note whether it produces the same brief color or only a fade.

Yellow indicates the wake-advertising cue; white indicates compatibility
reconnection. A single blue, purple or other blink is diagnostic evidence,
not by itself proof of the Switch's actual radio message. A failed second
wake or renewed player-1 claim keeps E02/E14 open. Preserve a short video if
convenient. Do not change settings or install a diagnostic merely to finish
this session. The [wake record](wake-grip-diagnostic-20261229.md) and
[Grip analysis](change-grip-order.md) explain the remaining event ambiguity.

## Session B: predeployment recovery and private-data gate

After a corrected candidate exists, verify the exact package manifest and
every image digest. Read both installed versions and all nine settings
blocks twice; make an owner-local device-bound backup and independently
compare the private ROM top area. Confirm the closed-case application USB
entry and normal return on this booting controller. Confirm the separate
application-independent RP2040 BOOTSEL and ESP32 ROM paths from the existing
qualified evidence. A software reboot into ROM is **application-dependent**;
it cannot prove recovery from a nonbooting application. The installer remains
blocked for a `hosts-v1` transition until the private-record restore and
mixed-pair recovery sequence are actually qualified. The isolated prior
sector trial does not establish full-area restoration. Keep the shell closed
while the controller boots. Stop the installation if any gate fails.

## Session C: separately authorized integrated installation and checks

Only after Session B and separate owner authorization, use the qualified
closed-case updater once. Verify both processor versions, package hashes,
nine settings blocks, calibration and pairing preservation before gameplay.
If a stage fails, stop; do not automatically retry or flash another build.
The independent recovery kit remains usable without the Mac application.

Perform these checks in one coordinated session, recording pass/fail,
processor versions and relevant timing:

| Area | Owner observation and release criterion |
| --- | --- |
| Switch 2 lifecycle | With confirmed Switch 2 as the selected/default paired host, start with Power alone; no A or other mode button is allowed. Repeat for several sleep/power cycles. Yellow wake cue must lead to screen wake, automatic menu control, and no unwanted reconnection in Change Grip/Order. Test both normal sleep and controller manual off. |
| Battery and power | Compare displayed battery and charging/external-power state during normal charge/discharge. Confirm low-battery warning and safe shutdown through natural discharge, without bypassing protection. Measure actual two-second Power latch and inactivity current/timing. |
| Profiles and programming | Confirm last-selected profile survives power cycles; exercise Capture + Power and Capture + D-pad selectors, then Plus+Minus entry/exit, one remap, turbo-rate change, bounded macro, cancellation and persistence. Reserved recovery/mode chords must remain effective. |
| Lighting and haptics | Compare configured RGB to the actual translucent button groups, including output transitions after remap, turbo and macro, then battery/charging priority; confirm rumble and trigger haptics. Measure current and report timing with effects active. |
| Mac and HHL | Test no-A cold USB attach, detection in each supported startup mode, software mode switch and same-device rediscovery. In both Leviathan and official HHL app, perform guarded read/edit/save/readback of representative settings and a backup/restore comparison. Confirm calibration survives reboot. |
| Startup shortcuts | On the later authorized integrated candidate, export private settings and shortcut backups in Leviathan over normal USB. Assign one Capture + Power and one Capture + D-pad slot, save and read back, then verify each cold start selects the intended profile. Verify plain Power restores the last durable profile, reserved recovery/mode chords retain priority, and HHL saves do not erase the shortcuts. Installed 4805 has no BA editor; do not attempt this on that diagnostic. |
| Input and modes | Sweep buttons, sticks, triggers and IMU; measure report freshness, latency, jitter and dropped input under RGB/rumble/charging. Test Switch 2 wired/wireless and each available GameCube, Wii, N64, XInput and Steam/SInput route without changing existing identities. |
| Update and recovery | Check updater preflight, exact image/version readback and reviewed rollback plan. A nonbooting recovery trial is not implied or required for ordinary acceptance; preserve the previously verified independent ROM paths and record any remaining physical recovery gap honestly. |

Switch 1-specific wake and native Switch 2 gameplay identity remain separate
research items; this acceptance session does not silently qualify either.
