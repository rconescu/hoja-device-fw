# GCU 1 closed-case RP2040 update

This package is for the GCU-R4K currently running RP2040 `1798120004` and
ESP32 `0xB005`. It can install RP2040 `1798360005` through the controller's
existing USB updater **without opening the case**. It does not change ESP32
firmware. No installation is started merely by opening the package.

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

Use `ClosedCaseRP2040.command` for this hotfix. The package also contains
older installation commands for other firmware pairs; those guides may ask
for the board buttons. The recovery kit and original images remain available
for a last-resort failure. A finished application that hangs before USB can
start is outside what the currently installed updater can recover by cable
alone. This installer minimizes that risk by preserving the bootloader and
writing only the verified application slot; it cannot eliminate it.
