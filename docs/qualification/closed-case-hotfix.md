# Sealed-case RP2040 hotfix route

**Status:** HOJA update-mode entry, flash-layout read, protected-region read and
return to installed firmware were physically verified with the case closed.
The `1798360005` application write has not been performed. ESP32 `0xB005`
does not need an update.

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

The HOJA bootloader checks that an application has plausible vectors and
binary info. It does not detect every possible hang in an otherwise valid
application. A completed application that hangs before accepting USB could
still require the board-button recovery route. The current hotfix is a
minimal change to the installed application; no claim of zero recovery risk or
physically reliable wake follows from these tests.

## Physical acceptance after authorized installation

1. Connect the GCU to the same Mac USB port in normal mode. Verify installed
   `1798120004 / 0xB005`, package hashes and the fresh nine-block backup.
2. Run the package's closed-case probe, which must return to the original pair
   with all nine blocks unchanged. Then run `install` and enter `INSTALL` only
   after the printed identity, layout and protected-region checks pass.
3. Verify `1798360005 / 0xB005`, all nine blocks, HHL recognition and awake
   Switch 2 menu control. Stop on any mismatch.
4. Sleep the Switch until the GCU is dark and a face button is inert. Start
   the GCU once with A held through illumination. Record yellow/white LED,
   screen wake and menu control. Repeat immediately after the next console
   sleep; the earlier installed build failed on this second cycle.
5. Repeat after a longer sleep and after manual GCU power-off. Record time to
   controller light, screen wake and menu control separately. A screen wake
   without gameplay reconnection does not pass.

Do not close GCU-05 or advance the installed baseline on a single successful
wake. Preserve the owner-local private receipt and backup outside public Git.
