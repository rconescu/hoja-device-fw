# GCU 1 closed-case RP2040 update

**Current controller reference: RP2040 `1798360006`, ESP32 `0xB005`.**
This is the preserved **historical `1798360005` installer**. Do not run its
`ClosedCaseRP2040.command install` or `resume` actions on the current
controller. No further firmware installation is authorized by this guide.
The current non-writing backup and ROM checks are described below.

**Current operating rule:** If the GCU boots, keep the case closed. Use its
software ROM/updater and radio-upload commands when USB communicates; do not
use SW14, SW15 or SW16 for routine preflight, installation or recovery. The
separate hardware-button recovery guide applies only if the controller cannot
boot. If it boots but USB does not communicate, diagnose the connection before
considering any other recovery path. Software entry depends on a working application and
cannot guarantee recovery from an image that fails before USB starts.
The board also already recognizes external ZL + Plus at startup for its HOJA
USB updater and ZR + Plus for ESP32 upload mode. These are application boot
chords, not independent ROM recovery. Source-only, no-write preflights for
both chords are recorded in [the pair backend qualification](closed-case-pair-backend.md).
For either chord, unplug USB and fully turn the battery-powered GCU off with
its external Power button before holding the chord and reconnecting USB.
Unplugging a still-running controller does not rerun its boot-input scan.
The firmware's ZL/ZR labels on this board refer to the **physical L/R shoulder
buttons**. They are digital inputs, separate from the analog L/R triggers.
The owner package includes a read-only radio probe option. The current
source probes physically passed both external chord routes on
`1798360006 / 0xB005`, including normal return after button release. See the
[physical receipt](closed-case-physical-20261228.md). Keep the shell closed
if the application boots even when its WebUSB command path fails.
The source-tree legacy `recovery/diagnose.py --standby` route is retired
because it asked for hidden buttons on a booting unit. Use the verified
`scripts/test-gcu-sram-standby.py` software-entry route for a supervised SRAM
diagnostic. Older, checksummed recovery kits remain preserved for the
nonbooting exception and are not silently rewritten by this source change.

This package was prepared for the GCU-R4K then running RP2040 `1798120004`
and ESP32 `0xB005`. It could install RP2040 `1798360005` through the controller's
existing USB updater **without opening the case**. It does not change ESP32
firmware. No installation is started merely by opening the package.

`ClosedCaseESP32.command` is the separately prepared radio route. Opening it
without arguments prints a plan and touches no hardware. The `probe` command
temporarily switches normal GCU USB to the onboard CH340, asks the ESP32 ROM
for its flash ID without writing, then asks you to use the external Power
button and reconnect USB to return to normal mode. This route must pass that
owner-attended physical probe before its `install` command may be used. The
radio `install` command requires its own explicit authorization and a typed
`WRITE ESP32 B005`. It is not part of the current RP2040 hotfix installation.
The radio helper recognizes the separately installed RP2040 `1798360006` for
probe and restoration planning. An actual radio restoration on that version
requires the verified private snapshot from immediately before its installation
and a fresh match against all nine live configuration blocks. The non-writing
CH340/ESP32 ROM flash-ID probe passed on `1798360006 / 0xB005` and returned to
normal USB on the same Mac port. It depends on a
working RP2040 application and does not replace independent ROM recovery.

## Historical 1798360005 installation record — do not repeat on 1798360006

1. Connect the GCU directly to the same Mac USB port with a data cable in
   normal `GCU 1` mode. Close the HHL configuration browser tab.
2. Double-click `ClosedCaseRP2040.command`, or run
   `./ClosedCaseRP2040.command probe` in Terminal. This checks the package,
   backup, installed firmware, USB port and bootloader, enters the existing
   updater, then returns to normal mode **without a flash write**.
3. Only after separately authorizing the write, run
   `./ClosedCaseRP2040.command install`. Read the printed identity and
   protected-region checks. Type the uppercase word `INSTALL` only when they
   match. Any other response cancels before writing.
4. The installer checks every written sector, confirms the preserved
   bootloader and private settings, restarts, then checks RP2040 `1798360005`,
   ESP32 `0xB005` and all nine configuration blocks. Next, confirm HHL
   recognition and test two consecutive Switch 2 sleep/wake/reconnect cycles.

If a transfer is interrupted and the controller reappears as `GCU 1 Update`,
keep the same Mac USB port and the private `Private Before 1798360005` folder.
`./ClosedCaseRP2040.command resume` checks the saved receipt, image and
protected areas before asking for the uppercase word `RESUME` and rewriting
the application slot. A resumed flash write requires separate authorization.

## Current non-writing checks

`Installer.command` execution remains
disabled while generic closed-case resume and mixed-pair radio recovery are
unqualified; its plan-only mode remains. For the current pair,
`PrivateClosedCaseROMTop.command --probe --snapshot PATH` verifies the full
private area through software-entered RP2040 ROM and returns to normal USB
without a flash write; see `PRIVATE-CLOSED-CASE-ROM-TOP.md`. The recovery kit
and original images remain available for a nonbooting failure. A finished application that hangs before USB can
start is outside what the currently installed updater can recover by cable
alone. This installer minimizes that risk by preserving the bootloader and
writing only the verified application slot; it cannot eliminate it.
