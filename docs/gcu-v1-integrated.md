# GC Ultimate V1 integrated release candidate

**Build 1798029733 is on hold for deployment.** Review the [qualification report](qualification/README.md)
and verify both ROM recovery paths before installing. The integrated archive contains a
standalone macOS recovery launcher and the prior stock firmware pair. The shared
configuration receiver rejects invalid input lengths, chunk bounds, focus indices and replies.

## Features and verification

- RP2040 battery, external power and charging reports use the ESP32 ADC and the BQ25180. The battery estimate uses the existing voltage curve and the three-sample median and deadband from the first trial. Measured voltage and charger state are serialized through Switch compatibility and native Switch 2 wired GameCube report paths. The console's indicators and voltage-to-charge accuracy remain physical checks.
- On a settled USB Switch connection or native wired GameCube connection, the RP2040 reuses the existing HCI bridge link to request ADC readings while Bluetooth is off. It polls the DMA link every 20 ms, validates the bridge's reply, and releases the bus after six seconds without a valid sample. The ADC-only path leaves the USB mux alone. An established Bluetooth transport takes priority. The original legacy baseband and all other wired modes keep their existing behavior.
- Genuine compatibility-mode bonds use the vendor FLOSS host, persist in settings and are restored for reconnection to an awake Switch 2. The existing FLOSS simulations include persisted bonds across reboot, reconnection, and page timeout. The initial HCI migration can change the Bluetooth identity and may reset settings. One fresh pairing follows migration.
- Native Switch 2 wired GameCube mode, input, rumble, motion and existing transports remain available from the selected vendor baseline. Verify them on the controller before accepting the release.

## Native wireless investigation

The audited original ESP32 can do Bluetooth Classic and Bluetooth LE 4.2. The stock bridge is dual-mode, with the RP2040 hosting FLOSS and handing HCI to the ESP32 over I²C. It supports ordinary LE advertisements through HCI. The HCI bridge does not schedule link-layer radio events. The original ESP32's installed SDK line and the current documented ESP32 controller configuration offer no verified 5 ms controller option. Espressif's documented 3.75 ms option is for S3 and C3. Bluetooth 6.2's Shorter Connection Intervals are a separate controller capability. Changing the host stack or its timing cannot add that capability to an existing controller. [ESP32 configuration](https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/kconfig-reference.html) · [ESP32-S3 configuration](https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-reference/kconfig-reference.html) · [Bluetooth SIG](https://www.bluetooth.com/bluetooth-core-6-2-feature-overview/)

| Path evaluated | Engineering result |
| --- | --- |
| Negotiate a longer interval after a fresh connection | Useful only after a link exists. The published console observations show 5 ms on the initial reconnect connection request. A peripheral host cannot request a parameter update before establishing that link. First-time pairing at a longer interval also does not establish sustained support once the console changes it. |
| BLE advertisement for wake with Classic gameplay | Advertising and Classic coexist on the bridge. The observed wake sequence proceeds into a native BLE reconnect. A vendor-supported cross-protocol handoff to the legacy Classic bond was not found. Nintendo documents that original Switch Pro controllers cannot wake Switch 2 with HOME. |
| Upstream HOJA native BLE or an ESP32-family reference | HOJA's native BLE build is wired to its nRF52 transport. The reference's verified vendor controller option is for different silicon. Integrating controller authentication requires a legitimate enrollment path for this R4K. |
| Custom host, proprietary radio controller patch or separate radio | A host rewrite still uses the original controller's closed link layer. No supported original-ESP32 alternative controller implementation was identified and no hardware change is part of this release. |

The physical question is whether the original ESP32 can accept and maintain the console-selected 5 ms link with a supported controller implementation. Source evidence establishes the unsupported configuration and the negotiation order. It does not prove a silicon impossibility. Native wireless enrollment, native HOME wake and wake-to-gameplay reconnection are outside this candidate. Switch compatibility remains the default wireless path. [Nintendo compatibility](https://www.nintendo.com/us/gaming-systems/switch-2/transfer-guide/) · [Public protocol observations](https://components.espressif.com/components/espp/switch2_pro)

## Installation and acceptance after the pre-deployment review

The following steps describe a controlled evaluation after both recovery paths have been verified.
To install the packaged B005 bridge offline, use the verified CH340 port with the bundled tools.
First run with **--probe**, then use **--write** for the explicitly approved migration.
Replace PORT with the actual macOS serial port. Use **usb** if macOS exposes the CH340 only over USB.

```sh
runtime/bin/python3.13 -E -s -B tools/recover.py radio bridge PORT --probe
runtime/bin/python3.13 -E -s -B tools/recover.py radio bridge PORT --write
```

1. Inspect the [recovery guide](gcu-v1-recovery.md) and verify the two ROM entry paths before changing either flash. For the radio, demonstrate RPI-RP2 can run the helper and that the ESP32 answers through CH340 in ROM mode using a non-writing ROM query. Confirm settings and the private calibration backup. Return the board to normal mode.
2. Install `rp2040/gcu_1.uf2` through RPI-RP2, then use the vendor ZR + Start radio update mode to load the bundled stock HCI bridge `0xB005`. Re-pair once and record versions. Confirm the current app's calibration checks. Recalibrate any control that needs it after the format migration.
3. Check the battery indicator over wireless Switch compatibility and while using native wired GameCube mode. Exercise several states of charge, active charging, external power without charging, and the low-battery indicator. Compare the reported levels to the actual cell reading or a reference measure. Record whether the console offers battery UI in its wired GameCube mode.
4. With the console awake, disconnect and reconnect, cycle controller power, then restart the console. Check that gameplay resumes with the stored bond. Confirm inputs, rumble, motion, input timing and all applicable wired modes. Check calibrated stick centers and trigger ranges.
5. Exercise rollback to the original version pair and compare the saved calibration after reconnect. Then decide whether to reinstall the candidate.
