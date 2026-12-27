# Sealed-case RP2040 hotfix route

**Status:** The owner authorized one closed-case RP2040 application write.
The exact packaged command installed `1798360005` and verified its application
readback, the preserved HOJA bootloader, the private top area, the running
`1798360005 / 0xB005` versions and all nine active configuration blocks.
The controller returned as `GCU 1` in normal USB mode. ESP32 `0xB005` was not
written. The owner subsequently tested several power cycles: gameplay
connection and reconnection improved, including starting the GCU before the
Switch 2 wakes, but no tested startup woke the sleeping Switch 2. The owner did
not observe the prior yellow blink. **Physical wake acceptance failed on
`1798360005`.** The RGB source requests a white pulse before the wake exchange,
so LED color alone cannot determine whether the radio transmitted. No second
installation or rollback has occurred. GCU-05 remains blocked on this defect.

## Why this route

The installed GCU firmware can request the existing HOJA USB updater over its
normal configuration interface. The closed controller entered `GCU 1 Update`
on the original Mac port, reported a 1 MiB flash with application offset
`0x8000`, stage header at `0xEF000`, and private top area at `0xF0000`, then
rebooted back to `1798120004 / 0xB005`. All nine configuration blocks matched
before and after. The normal and updater USB modes share VID/PID `2E8A:10C6`;
the installer also checks product string, manufacturer, vendor interface,
layout and Mac port. A further read-only comparison showed the physically
installed 32 KiB HOJA bootloader exactly matches the preserved `1798120004`
image (SHA-256 `ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48`).
The installer now refuses an unexpected bootloader before any flash write.

The earlier closed-case workflow copied a complete UF2 into RP2040 ROM USB.
The prepared `1798360005` BIN has different first 32 KiB bytes from the
installed `1798120004` image. The new installer therefore uses HOJA's
application-only protocol, preserving the currently installed bootloader.
It double-checks firmware and settings, then writes and reads back one 4 KiB
application sector at a time. HOJA erases the application's first sector when
the update begins and buffers its replacement until a successful reboot. A
cut-short transfer therefore leaves the application structurally invalid so
the existing bootloader can return to update mode after USB reconnect.

The package provides `ClosedCaseRP2040.command probe` and `install` plus an
owner-facing `READ-ME-FIRST-CLOSED-CASE.md`. Opening the command without an
argument defaults to the read-only probe. `probe`
is read-only and returns to the original firmware. `install` requires a typed
`INSTALL`, privately saves the RP2040 top 64 KiB and a receipt before writing,
then checks the application, protected bootloader and private area by readback.
If the update is interrupted and the controller appears again as `GCU 1
Update`, `resume` verifies that private receipt, the same Mac USB port, boot
hash, top-area hash and candidate hash before requesting a typed `RESUME`.
The standard recovery kit and original firmware remain untouched.

## ESP32, when a radio update is actually needed

The installed RP2040 application has a manufacturer USB command for baseband
upload. Source inspection shows that it reboots into ALTFLASH and routes the
same external USB cable to the onboard CH340. The RP2040 radio driver includes
an EN-edge guard for the CH340 DTR/RTS reset sequence. The separately packaged
`ClosedCaseESP32.command` defaults to a plan-only display and has an
owner-attended, non-writing `probe`; it uses the bundled CH340 transport with
the documented modem-control command and esptool's standard reset sequence.
The exact cable/mux/ROM transition and external Power-button exit have **not**
yet been physically qualified in this route. Its flash command remains gated
on that probe and separate owner authorization. The current hotfix does not
write ESP32. A nonfunctional RP2040 application would first need repair through
the preserved HOJA USB updater, if it still enumerates.

The first emulator trial exposed an actual tooling defect: esptool 4.14's
Unix reset path used a file-descriptor operation unavailable to the direct
CH340 USB adapter. The isolated wrapper now sends esptool's paired DTR/RTS
changes as CH340 control requests. Its non-writing ROM `flash_id` command
passed through the exact packaged wrapper, mocked USB transfers and ESP32 ROM
emulator; the disposable flash image stayed byte-identical. A separate
corrupted disposable ESP32 image was then restored with the exact packaged
auto-reset wrapper and verified against all three `0xB005` image regions.
The existing
manual-button CH340 recovery adapter separately passed its original full
restore emulation after the shared fixture change. The emulator selects the
ROM strap in advance, so these tests do not prove the physical R4K mux or
reset wiring works through the closed case.

## Qualification

- Real hardware, no flash write: entered HOJA update mode twice through normal
  USB, read layout and protected regions, rebooted and verified
  `1798120004 / 0xB005` plus all nine blocks.
- Fake flash/USB: five tests cover application-only writes and readback,
  protected ranges, interruption before the first sector and after each of
  three completed sectors, same-slot resumption, image overflow, bootloader
  mismatch, receipt mode and tamper rejection. The exact production command
  builder is exercised. The exact packaged installer also completed a
  canceled-install run on the real controller: it entered update mode, read
  the protected ranges, made no flash write, returned to normal firmware and
  found all nine settings blocks unchanged.
- Candidate source: `55d43ba` plus
  `patches/installed/55d43ba-wake-startup-reliability.patch`, library
  `1993ebf`; two target builds matched UF2 SHA-256
  `d05dbd061eea7fcfa8e5f77dcaeca3f10632780e7209f4f199e691ff3792acf0`.
- Package: the owner-local `GCU-R4K-Enhancement-Installed-Hotfix-1798360005`
  installer verifies its own files, the recovery kit, firmware image, original
  pair, and calibration archive before entering update mode.
- Authorized installation: the exact 39-file package at installer-tool commit
  `114a80c` passed the normal-USB source-pair and private-backup checks, read
  the installed bootloader and private top area, and received the owner's
  typed `INSTALL`. Every application sector and the complete image matched
  readback. Bootloader and private top-area hashes stayed unchanged. After
  reboot, normal USB reported RP2040 `1798360005`, ESP32 `0xB005`, and nine
  settings blocks identical to the private before snapshot. A private
  64 KiB top-area copy and installation receipt were saved outside Git.
  The exact at-install package is preserved owner-locally as
  `GCU-R4K-Enhancement-Installed-Hotfix-1798360005-At-Install` with SHA-256
  `9c61891bfd2990529e422154b398277a1e42d634cd71d8c4ee1a95fcc460d2ec`
  for its `SHA256SUMS`. The active owner package was later refreshed only for
  the offline ESP32 diagnostic wrapper (manifest SHA-256
  `f9be7040c9015cc51c1a199a572237fa70b83b58f985d8ca95574939a2eb7e69`);
  no further firmware write occurred.

The HOJA bootloader checks that an application has plausible vectors and
binary info. It does not detect every possible hang in an otherwise valid
application. A completed application that hangs before accepting USB could
still require the board-button recovery route. The current hotfix is a
minimal change to the installed application; no claim of zero recovery risk or
physically reliable wake follows from these tests.

## Next diagnostic, without a firmware write

The passive Mac scanner can compare the controller's transient addressed
advertisement with the owner-only identity reference while the GCU is
battery-powered and the Switch sleeps. Its reference may be the pre-install
`1798120004` snapshot because all nine blocks matched immediately after the
`1798360005` installation; the scan **does not recheck current firmware or
pairing**. If the Mac observes a beacon but the screen remains dark, inspect
console reception, enrollment and timing. If neither observes it, investigate
boot guards, PMIC status and radio startup; a Mac miss is inconclusive alone.
Any more detailed cold-boot trace would require a separately reviewed firmware
build because a RAM-only helper cannot persist through the GCU's ship-mode
power-off. No new firmware write is implied by this diagnostic plan.

## Physical acceptance still needed

1. With the Switch 2 awake, start the unplugged GCU using A + Power. Confirm
   it controls a menu and shows a battery indicator.
2. Sleep the Switch until the GCU is dark and a face button is inert. Start
   the GCU once with A held through illumination. Record yellow/white LED,
   screen wake and menu control. Repeat immediately after the next console
   sleep; the earlier installed build failed on this second cycle.
3. Repeat after a longer sleep and after manual GCU power-off. Record time to
   controller light, screen wake and menu control separately. A screen wake
   without gameplay reconnection does not pass.
4. Confirm HHL recognition and calibration on the installed build. The Mac
   installer verified all nine raw settings blocks; the app workflow and
   console behavior have not yet been checked after installation.

Do not close GCU-05 or advance the installed baseline on a single successful
wake. Preserve the owner-local private receipt and backup outside public Git.
