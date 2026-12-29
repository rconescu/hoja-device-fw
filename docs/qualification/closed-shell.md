# GC Ultimate V1 closed-shell testing and updates

**Historical investigation.** The installed reference is now
`1798360006 / 0xB005`; follow the current
[firmware completion roadmap](../firmware-completion-roadmap.md) and
[closed-case owner guide](closed-case-owner.md). A booting controller must
remain closed even when a software probe fails. The older pending-test notes
below describe the `1798035900` checkpoint, not current release acceptance.

This checklist applies to the physically installed GCU-R4K pair, RP2040 **1798035900** and ESP32 **0xB005**. The owner verified play and a battery indicator on Switch 2 using Switch compatibility mode. Keep that pairing, the installed firmware and the current calibration while running the non-writing checks below.

## Check the BLE radio

1. Disconnect the controller from the console. Turn it fully off, hold **A**, and plug it into the Mac with a USB data cable. Release **A** once the controller starts. This selects wired Switch mode and keeps the controller powered.
2. Close HHL Gamepad Config to prevent an automatic connection. Open **GC Ultimate BLE Check.app** in **GCU-R4K-Local**, click **Start Scan** and allow Bluetooth access if macOS asks. Wait for **Scanning**. Alternatively, open the scan list in LightBlue on a nearby iPhone or Mac and leave it open. [LightBlue](https://apps.apple.com/us/app/lightblue/id557428110)
3. Briefly press **Start (+)** and **Select (−)** together while the controller is already running. Look for **GCU 1**, possibly followed by your custom controller name. The installed firmware uses a 30-second configuration advertising window. The Mac app checks the HOJA configuration service UUID and stops at the first discovery. With LightBlue, watch the scan list without selecting the controller. If there is another HOJA controller nearby, turn it off for this test.
4. Record whether the beacon appeared. A detection demonstrates over-the-air BLE advertising from this board, through the installed RP2040 host and ESP32 bridge. If neither scanner sees it, repeat once with the scanner open and close to the controller. Record the boot mode and output if it still fails. A timeout leaves the radio capability unconfirmed. There is no pairing, configuration save or firmware installation in this test.

**Physical result.** The replacement app launched in the Mac desktop session, macOS displayed the app's first-run Bluetooth consent prompt, and the app advanced to scanning after consent. It detected **GCU 1 at −53 dBm** with the physical controller connected by USB. This qualifies ordinary BLE advertising on **1798035900 / 0xB005** with the shell closed. Native Switch 2 enrollment, the 5 ms link and HOME wake remain unverified.

The earlier direct Swift invocation crashed under first-run Bluetooth consent because it lacked an app bundle with the required usage description. The source now exits with launch instructions before using CoreBluetooth if run as a script. To rebuild the Apple Silicon app locally with Xcode installed, run `sh scripts/build-gcu-ble-check.sh` from this repository. Use Finder to open the built app. [Scanner source](../../scripts/scan-gcu-ble.swift) · [Apple Bluetooth usage description](https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription)

The currently installed firmware also supports **native wired Switch 2 GameCube identity**. With the controller off, hold **Y** while plugging its USB data cable directly into the Switch 2 or its dock. Release **Y** after startup and test that the console accepts it in the GameCube controller mode. Direct native wireless registration still needs a console-recognized enrollment for this board and corresponding firmware. [HHL GameCube mode](https://docs.handheldlegend.com/s/portal/doc/modes-pairing-hoja-controllers-H61Dy3zPjm) · [Native wake evidence](home-wake.md)

## Qualify the update entry points before a future install

Each row describes a separate check. Turn the controller off before inserting USB with a chord held. Use the ordinary labeled buttons on the shell. Perform the checks one at a time and confirm both installed versions after each return to normal mode.

| Route | Non-writing acceptance check | Dependency and return |
| --- | --- | --- |
| RP2040 HOJA USB updater | Hold **ZL + Start** while plugging into the Mac. Identify **GCU 1 Update** or the named HOJA update drive. Record the board ID from the update interface if available. Use **Restart from bootloader** in HHL Gamepad Config if offered, or disconnect and restart without the chord. Limit the preflight to inspecting and exiting the update interface. | The installed HOJA bootloader starts this mode from a request by the running RP2040 application or from its own invalid-application check. An RP2040 application that hangs with a plausible image header can bypass that check. |
| ESP32 onboard USB serial | Hold **ZR + Start** while plugging into the Mac. Verify exactly one onboard WCH CH340, then use a read-only ROM flash-ID probe with the vendor's modem-control reset sequence. CH340 discovery verifies the USB mux and adapter. A ROM flash ID verifies the auto-reset path as well. | The RP2040 enables the USB serial route and runs the update-mode reset handling. The ESP32 ROM loader works independently of the ESP32 application. The current standalone recovery probe assumes manual ROM entry with SW16. Return from the USB serial mode by ending the update session, disconnecting USB and starting normally with no chord. |

These closed-shell entry checks are pending on the installed pair. Earlier qualification exercised the manufacturer updater and its CH340 transport using fixtures. The previously tested SW14, SW15 and SW16 recovery remains the application-independent service path. [HHL update chords](https://docs.handheldlegend.com/s/portal/doc/kickstarter-edition-PsA7fEmGfD) · [Physical ROM verification](physical-rom-preflight.md)

## Prepare the next closed-shell release

1. Default to USB and keep the installed HOJA bootloader and B005 radio firmware in place for RP2040-only changes. Use a pinned, board-checked local payload with an offline hash and application-range check. Verify the exact write set and preserve the settings and calibration ranges. Keep the previous application and private calibration backup accessible from the Mac. Qualify successful re-entry, readback, restart, version checks and pairing persistence on the exact packaged release.
2. Qualify the sealed-case radio route separately before shipping a release that needs a radio change. Add a separately labeled auto-reset, ROM-only flash-ID preflight to the offline kit using the official CH340 signal sequence. Validate that the existing manual recovery transport retains its behavior. Exercise missing serial, incorrect USB device, failed sync, interrupted transfer, version mismatch and return to normal mode. Allow writes only after explicit authorization and use the same probed device for a verified write.
3. Verify the existing HOJA bootloader under an interrupted application write. The current update path preserves the loader and writes the application's first sector last. Its boot-time structural check handles a missing header. A structurally valid image can still crash before reading the front buttons. For stronger recovery, evaluate a bootloader-level **ZL + Start** check and an application startup acknowledgement with bounded watchdog retries. Confirm that the board's input and power initialization can run in the loader before choosing the implementation. Measure image and flash capacity before proposing a dual-image rollback layout on the 1 MiB device.
4. Treat a loader replacement as a separate, higher-risk change. Test invalid application, boot loops, power interruption during updates, loss of either application and restoration from the sealed case on an equivalent board before considering it for this controller. A bootloader in flash still depends on its own flash sector. Keep a booting controller closed even if a closed-case recovery route fails; stop and diagnose the route. Hardware-button recovery is a last resort only if the controller cannot boot.

Routine updates can use the existing external-button paths once physically verified. The sealed-case recovery boundary for failed application and bootloader cases is a separate acceptance requirement. Preserve the known-good ROM recovery kit and original backups.
