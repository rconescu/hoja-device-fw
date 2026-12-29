# Restore your GC Ultimate V1 on a Mac

**Last-resort, nonbooting-controller guide.** If the controller still boots or
appears as `GCU 1` or `GCU 1 Update` on USB, keep the case closed. Use the
current closed-case recovery and update package instead. Do not open the shell
for routine preflight or to reach SW14/SW15/SW16 while the controller boots.
If it boots but USB does not communicate, diagnose the cable and software
state with the shell closed. The hardware-button steps below are reserved for
a controller that cannot boot.

This kit is for the Kickstarter **GCU-R4K** and an Apple Silicon Mac. Save this **GCU-R4K-Recovery** folder and the adjacent **Private Calibration** folder on your Mac or an external drive. Both work outside the development repository. Keep Private Calibration with your own backups.

For a nonbooting controller, you need a USB data cable and access to the board buttons. **SW14** and **SW15** are on the rear and **SW16** is on the component side. Open the controller only if it cannot boot. The ROM entry paths were physically checked previously; a complete private-data restoration remains unqualified. [HHL Kickstarter flashing guide](https://docs.handheldlegend.com/s/portal/doc/flashing-guide-gc-ultimate-kickstarter-edition-3DO2Pev5EB)

## Open the recovery kit

1. Extract the archive with Archive Utility if needed. Keep its files together.
2. Double-click **Recover.command** in the extracted folder. You can also drag it into Terminal and press Return. The launcher verifies SHA-256 checksums before showing the menu. If verification fails, use an intact copy of the kit.
3. Close HHL Gamepad Config. Disconnect unrelated Pico boards and USB serial adapters. Choose a menu operation. Firmware restores and calibration writes ask for **YES**.

The launcher bundles Apple Silicon Python, USB and serial tools. It uses the onboard CH340 directly over USB if macOS does not expose a serial port. It works offline without Codex, Homebrew or a development checkout.
The current launcher source also requires an explicit `NONBOOTING`
confirmation before any hardware-button menu or guided operation. If the
controller or its USB updater boots, leave the shell closed and use the
closed-case path; a failed cable or USB probe alone is not a reason to open it.

## Last-resort hardware recovery when the controller will not boot

Choose **9** for a guided preflight without flash writes. The launcher checks the original version pair
and the private calibration archive, then guides you through both hardware ROM routes and back to
normal mode. The steps below describe what it does.

1. Plug in the R4K. Hold **SW15**, tap **SW14**, and release **SW15**. Finder should show **RPI-RP2**. Choose **1** and verify the launcher sees the ROM and drive. BOOTSEL identifies the chip family. Use your PCB button sequence to identify the board.
2. Hold **SW16** continuously. Choose **2** and confirm the RAM-only helper. Keep holding **SW16** until RPI-RP2 disappears. You can hold SW16 through the next menu step. The helper is loaded into RAM and affects the mux and reset pins temporarily.
3. Choose **3** to ask the ESP32 ROM for its flash ID. A successful result includes an ESP32 chip and a detected flash ID. Release SW16 after this check. Stop before deploying the candidate if either ROM check fails. Tap **SW14** or unplug and reconnect normally to return to application mode.

## Historical integrated-candidate procedure

This archived procedure is not the current route for an operational
`1798360006 / 0xB005` controller. Do not use it to install or preflight a
booting controller. In the historical integrated package, mode **10**
includes the recovery preflight. It verifies the original firmware and backup, probes the ESP32 ROM,
then asks separately before writing the stock B005 radio and the candidate RP2040. If radio
verification fails, the launcher stops before the candidate UF2. After the RP2040 ROM drive detaches,
reconnect normally and confirm the candidate version printed by the launcher and radio **0xB005**
in HHL Gamepad Config. The separate recovery-only package continues to offer the original version pair.

## Recover from a failed or interrupted update

| What happened | What to do |
| --- | --- |
| Firmware boots, but its behavior is wrong. | Keep the case closed. Use the current closed-case update/recovery package and its software updater or ROM entry only after checking the exact firmware pair, private backup and USB connection. Do not use this hardware-button menu on a booting controller. |
| Neither RP2040 application nor its USB updater boots, and the radio is known to be original. | Use SW15 and SW14 even with a blank application. Choose **5**, reconnect normally, then **6** and **7**. |
| ESP32 application fails, but the RP2040 application or updater still boots. | Keep the case closed. Use the reviewed software ALTFLASH/CH340 route to diagnose the radio; do not use this hardware-button menu. |
| Neither RP2040 application nor updater boots. | Complete steps **1**, **2**, and **3** above. Choose **4** if radio restoration is required and wait for its verified digests. Enter RPI-RP2 again and choose **5**. Reconnect normally and run **6**, then **7**. |
| Cable came out during an update. | If `GCU 1` or `GCU 1 Update` still appears, keep the case closed and use the reviewed same-port software resume plan. If neither application nor updater boots, use the last-resort hardware ROM procedure. For interrupted radio migration, restore the original radio before the original RP2040, then verify both versions and private data. |
| Firmware boots and configuration or calibration is missing. | Keep the case closed. Compare the private backup, use the current closed-case restore or official HHL configuration workflow as appropriate, and verify the data afterward. This last-resort hardware menu is unnecessary. |

The radio restore writes the original bootloader, partition table and app and checks each written region. It leaves flash outside those image regions alone. The private calibration backup covers original firmware **1752900969**. For the newer candidate, use HHL’s calibration screens.

## Troubleshooting

The checks below apply only after the controller fails to boot. If it boots
but USB does not respond, leave the shell closed and diagnose the cable,
Mac port, USB mode and application state using the current closed-case guide.

- **No RPI-RP2 drive.** Try a direct port and a USB data cable. Confirm you are holding SW15 during SW14 reset. If Finder and option **1** still see nothing, stop for board service. SWD needs verified contact points and a 3.3 V probe.
- **RPI-RP2 disappeared after a copy.** This is expected. After the RAM helper, choose **3**. After the stock application, reconnect normally and choose **6**.
- **CH340 never appears or flash ID fails.** Re-enter RPI-RP2 and hold SW16 through the USB transition. Unplug other CH340 adapters. Check macOS USB accessory approval if prompted. The direct USB route does not need a device in the list of macOS serial ports.
- **RAM helper path fails and RPI-RP2 works.** Use **5** to restore original RP2040 first. Disconnect USB. Hold **ZR + Start** as you reconnect USB to enter HHL wireless flash mode. Use **3** and **4** if the ESP32 ROM responds. This fallback requires a functioning RP2040 application.
- **Both radio paths fail.** A technician can verify ESP32 UART0, GPIO0, ESP_EN and ground and use a 3.3 V serial adapter if access permits. The onboard CH340 can affect line access. Direct-pad recovery remains unverified on this controller.
- **Version check fails or calibration differs after reconnect.** Close HHL Gamepad Config, reconnect normally in Switch or Steam mode and retry **6** before **7**. Use a separate copy of your backup if the adjacent folder is missing or damaged. The launcher rejects a legacy calibration write onto newer firmware.
