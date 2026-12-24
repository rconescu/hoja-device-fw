# GCU-R4K native wake integration candidate

This is an **opt-in RP2040 build for controlled physical evaluation**, paired with the already installed ESP32 HCI bridge `0xB005`. It is not installed on the controller and has not yet demonstrated production standby current, persistent bonding on this hardware, or automatic wake-to-gameplay reconnection. The known installed baseline remains RP2040 `1798035900` plus ESP32 `0xB005`.

## Implemented path

1. Native GameCube USB pairing uses the same Slippi-mode GCU address that passed the SRAM enrollment experiment. The console address and key are saved in isolated record ID 6. Classic Switch pairing remains separate.
2. A Classic Switch sleep command, or the end of the existing saved-host reconnect grace, requests standby only with both bonds, the expected bridge, a valid PMIC reading and a fresh battery estimate of at least 20%. Other modes retain their prior power behavior.
3. Standby stops normal tasks and the ESP32 radio, holds the HOME matrix row active, samples battery through the bridge every five minutes, and checks charger status every 100 ms. Manual Power, inadequate reserve and repeated PMIC errors use the original ship-mode shutdown. Charger arrival reboots ordinary firmware. The production loop uses the 48 MHz clock that passed the separate SRAM timing trial. Standby current has not yet been measured.
4. HOME starts the physically proven direct HLINK/HCI advertisement under the GCU's own native address, then sets one-shot Classic Switch Bluetooth boot memory and reboots to page the saved gameplay host. The SRAM experiment woke the Switch 2 display with this advertisement, without an observed BLE connection during nine seconds. The complete production handoff remains to be tested.

## Offline qualification

- Arm GNU 15.3.Rel2 and Pico SDK 2.2.0 built RP2040 epoch `1798120001`, with `GCU_NS2_USB_ENROLL=ON GCU_RECONNECT_GRACE=ON GCU_NATIVE_WAKE=ON` and no BLE probe logging.
- The HOJA library source revision is personal-fork commit `03409a7`; the parent firmware commit and full dependency pins are recorded in the owner-local package after publication.
- UF2 SHA-256: `cce3e5f4ce9698de66ab7b17eaf9ceef85bb217e6c7e7d6cd7e036f3a071b089`.
- BIN SHA-256: `6e1ec589bdd547459a42f918908328ab40cc4748e02e0301a3d2a725bd8b0ee9`.
- Linked RP2040 application uses 444,428 bytes flash of 956 KiB and 134,684 bytes RAM of 256 KiB. These are linker resource totals, not runtime peak measurements.
- The production standby source passed host fault tests under AddressSanitizer and UndefinedBehaviorSanitizer: missing bond, low battery, manual Power, HOME wake and Classic boot selection, charger arrival during idle and radio startup, failed radio exchange, and PMIC read failure. The pairing store's previous fault suite remains applicable. No target-binary emulator currently models the R4K charger, bridge and Switch 2 RF behavior together.
- With all three new build options off, the pinned build at epoch `1798035900` reproduces the installed UF2 byte for byte: `a9ff9b953c90767ec441dc75b5d97e4a51b71e58bc6819066114738547d49e53`.
- The exact [packaged installer source](../../scripts/install-gcu-native-wake.py) passed its offline `--verify-only` path, read-only `--preflight` on the attached `1798035900 / 0xB005` GCU, and a cancellation before software BOOTSEL. Six mocked control-flow cases cover write ordering, changed USB port, missing ROM, interrupted transfer and calibration mismatch. No flash write was requested. The older integrated package installer is pinned to 1798035900 and is not used for this image.

Rebuild using [`scripts/build-gcu-v1.sh`](../../scripts/build-gcu-v1.sh) with the pinned Arm GNU toolchain ahead of `PATH`, `PICO_SDK_PATH` set to Pico SDK 2.2.0, `SOURCE_DATE_EPOCH=1798120001`, and the three build flags above. Use a separate `GCU_BUILD_DIR`.

## Physical acceptance boundary

Before a flash write, verify the existing recovery kit and both ROM paths without writing, confirm original firmware and calibration backups, and confirm the package hashes. A flash requires separate owner authorization. The owner-local `Install.command --verify-only` and `--preflight` options are non-writing; `--install` asks for explicit confirmation before software BOOTSEL and again before UF2 transfer. After installation, confirm HHL configuration and ordinary Classic gameplay first. To enroll the native GameCube identity, disconnect the GCU from the Mac, hold the physical **Y** face button with Power while connecting a USB data cable to the awake Switch 2, and let the console complete its wired pairing exchange. The GCU-R4K maps Y to the north face position and that boot position to Slippi/native wired GameCube mode in its configured AXBY layout. The earlier SRAM enrollment saved its bond only on the Mac, not on the controller; the persistent record must be established and checked on this firmware. Then start Classic Bluetooth with **A + Power**, confirm gameplay, put the console to sleep and test battery HOME wake, the screen staying on and automatic gameplay input. Repeat across power cycles. Measure standby current and battery drain before claiming efficient long-duration operation. Restore the previous firmware through the verified recovery kit if power, calibration, configuration or gameplay regresses.

The owner-local package is `GCU-R4K-Local/GCU-R4K-Native-Wake-RC/`. The separate standalone recovery kit is `GCU-R4K-Local/GCU-R4K-Recovery/`. Neither the private bond nor calibration backup is in the source repository or release package.
