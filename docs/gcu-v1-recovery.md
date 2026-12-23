# GC Ultimate V1 recovery

This guide covers the Kickstarter GCU-R4K. The recovery images match the original installed RP2040 release `1752900969` and ESP32 baseband `0xA02C`. Keep the original private calibration directory. Both images, the RAM helper and the utilities have passed offline checks. No board has been put through these steps yet.

## Start here

For the standalone Apple Silicon archive, begin with the [owner guide](qualification/recovery-owner.md)
and open **Recover.command**. The standalone archive bundles Python and its dependencies.
The manual steps below also document the earlier wheelhouse package.

1. Extract the package to a writable folder. Leave the subfolders together.
2. On the Apple Silicon Mac with Python 3.13, open Terminal in the extracted folder. Run `sh tools/setup-tools.sh` to check the hashes and install the bundled tools into the folder's virtual environment. This installation works offline.
3. If the controller is working and you are preparing to install the release candidate, first record firmware versions and calibration. Keep a copy of the three existing calibration files outside the package. Leave the controller disconnected between recovery steps when instructed by the guide.

## Restore the controller processor

With USB plugged in, hold **SW15** on the rear of the board. Press and release the reset button **SW14** while holding SW15, then release SW15. Finder should show **RPI-RP2**. This volume is provided by the RP2040's ROM even if application flash cannot boot. For the original setup, copy **gcu-r4k-installed-release/gcu_r4k.uf2** to the volume. It should eject itself. If the radio also needs recovery, follow the next section before doing this final RP2040 restore. The physical buttons and enclosure access are illustrated in the vendor guide. [Hand Held Legend R4K recovery guide](https://docs.handheldlegend.com/s/portal/doc/flashing-guide-gc-ultimate-kickstarter-edition-3DO2Pev5EB)

If RPI-RP2 never appears, try a known USB data cable and the direct Mac port, confirm the board is powered, and confirm SW15 and SW14 on the actual PCB. The published layout exposes SWD and SWCLK at RP2040 U8 pads 25 and 24 but shows no separate routed debug header. A technician would need to verify accessible contacts, ground and target reference voltage before using a 3.3 V SWD probe. SWD is an unqualified service option on this unit. [R4K PCB layout](https://github.com/HandHeldLegend/GC-Ultimate/blob/e276dd94d4207267c65aa9eff676fd22339c4b12/HW/Projects/Main_R4K/UGC_Main_R4K.kicad_pcb)

## Restore the wireless processor even if the controller firmware is broken

The vendor's **ZR + Start** USB startup and its config app both need a working RP2040 application to select the CH340. The original RP2040 release already contains the serial load mode. This can be used after a BOOTSEL restore even if the ESP32 application fails. For a route independent of either application, use the **RAM helper** below. It runs in RP2040 SRAM and selects the existing board UART bridge.

1. Identify SW14, SW15 and **SW16** on the R4K PCB. SW16 is on the component side in the published layout and is the ESP32 boot strap button. Bring up **RPI-RP2** with SW15 and reset.
2. Hold **SW16** while copying **ram-recovery/gcu-r4k-radio-recovery.uf2** to RPI-RP2. Keep SW16 held until the RPI-RP2 volume ejects and a USB-serial device appears. Then release SW16. The helper holds the ESP32 in reset, switches USB to the CH340, waits, then releases ESP32 reset. The ESP32 should then be in its UART ROM loader.
3. Identify the new `/dev/cu.*` serial port with `ls /dev/cu.*`. Disconnect other CH340 adapters first. Run the command below, substituting the exact new port. The default prints a plan. Add `--write` only when ready to restore. Wait for three verified flash digests.

```sh
.venv/bin/python tools/recover.py radio original /dev/cu.REPLACE_WITH_R4K_PORT
.venv/bin/python tools/recover.py radio original /dev/cu.REPLACE_WITH_R4K_PORT --probe
.venv/bin/python tools/recover.py radio original /dev/cu.REPLACE_WITH_R4K_PORT --write
```

4. If the write is interrupted or the port disappears, enter RPI-RP2 again and repeat the RAM helper and radio restore. The ESP32 UART ROM loader is independent of the written bootloader, partition table and application. If the CH340 appears but the ESP32 does not answer, first retry with SW16 held through release. If it still fails, restore the stock controller UF2 via SW15 and try the vendor ZR + Start route. Stop for board service if neither route can reach the loader.
5. Restore the original RP2040 UF2 through RPI-RP2. Reconnect normally and verify the RP2040 reports `1752900969` and ESP32 reports `0xA02C`. Pair the controller again if the console needs it. Compare calibration before deciding whether to restore it.

The script targets the pinned bootloader at `0x1000`, partition table at `0x8000` and app at `0x10000` with the vendor image headers preserved. It leaves other partitions outside the written sectors alone. The RAM helper only uses the USB mux and ESP reset GPIOs. Its UF2 contains SRAM addresses exclusively. The RP2040 ROM starts RAM UF2 images after they are copied. The helper does not change either chip's nonvolatile storage. [RP2040 datasheet §2.8.4](https://datasheets.raspberrypi.org/rp2040/rp2040_datasheet.pdf#page=146) · [Espressif boot-mode selection](https://docs.espressif.com/projects/esptool/en/latest/esp32/advanced-topics/boot-mode-selection.html)

## Service connections

| Board connection | Published R4K evidence |
| --- | --- |
| RP2040 boot and reset | SW15 connects USB_BOOT through the board circuit to flash selection. SW14 grounds RP_RUN. |
| USB selector | RP2040 GPIO24 is USB_EN, active low. GPIO25 is USB_SEL. The RP2040 is the default route and selecting high connects USB to the CH340. |
| ESP32 boot and reset | SW16 grounds ESP_IO0 (U1 pad 23). ESP_EN is U1 pad 8 and shared by RP2040 GPIO26 and the CH340 reset circuit. The helper drives it low and then releases it to the board pull-up. |
| ESP32 UART0 | U1 pad 30 ESP_RX0 and U1 pad 31 ESP_TX0 connect to the CH340 at U12. If the onboard path fails, a technician can use these named 3.3 V UART signals and verified ground after checking access and bus contention. |
| ESP32 strap | GPIO0 must be low at reset for UART download. GPIO2 must be low or floating. Check the actual unit if default strapping disagrees with the layout. |

The 2025 R4K PCB is the pin reference. The older XML netlist has different wiring. These are documentary connections. The ROM helper, SW16 population and serial enumeration on the physical unit remain unverified. [R4K PCB layout](https://github.com/HandHeldLegend/GC-Ultimate/blob/e276dd94d4207267c65aa9eff676fd22339c4b12/HW/Projects/Main_R4K/UGC_Main_R4K.kicad_pcb) · [ESP32-PICO-MINI-02 datasheet](https://documentation.espressif.com/esp32-pico-mini-02_datasheet_en.pdf)

## Compare or restore original calibration

Use a normal USB connection with the original controller firmware running. Close HHL Gamepad Config before using the utility. On this Mac the original captures are in `~/git/gc-ultimate-v1/.git/recovery/device-calibration`.

```sh
.venv/bin/python tools/calibration.py check ~/git/gc-ultimate-v1/.git/recovery/device-calibration
.venv/bin/python tools/calibration.py compare ~/git/gc-ultimate-v1/.git/recovery/device-calibration
.venv/bin/python tools/calibration.py restore ~/git/gc-ultimate-v1/.git/recovery/device-calibration
```

Run `restore` only if `compare` reports a difference. The tool targets only the original R4K firmware and verifies all three blocks before issuing Save All. Reconnect afterward and run `compare` again to check persistence. For the release candidate, use HHL Gamepad Config to check calibration and run its current stick, trigger and gyro calibration if needed. The old stick and trigger layouts and the current layout require different values and fields. The saved legacy calibration also remains usable after a rollback.
