# GC Ultimate V1 Switch 2 development

For the newer own-identity SRAM enrollment, physically observed HOME display wake and opt-in powered-standby build, see the [native wake integration candidate](qualification/native-wake-rc.md). The older investigation below records the baseline and earlier checkpoints.

For a BLE radio check and future USB updates using the controller's external buttons, see the [closed-shell checklist](qualification/closed-shell.md).

## Source and branch selection

| Repository | Compared refs | Role |
| --- | --- | --- |
| [GC-Ultimate](https://github.com/HandHeldLegend/GC-Ultimate/compare/bt_update...master) | `master` `e276dd9`, `bt_update` `69e33b0` | R4K PCB, assembly data and historical firmware |
| [hoja-device-fw](https://github.com/HandHeldLegend/hoja-device-fw/tree/baa99ab95c5b86eaf5522de63ef5bdee8f4cd0a8) | `main` `baa99ab` | Canonical device builds, including `rp2040/gcu_1` and its `gcu_r4k` publication alias |
| [HOJA-LIB-RP2040](https://github.com/HandHeldLegend/HOJA-LIB-RP2040/tree/faf3cad6e87d7e7f49f8e9540650865475d79a9c) | `master` `faf3cad` | Controller transports, power, settings, input and bootloader implementation |
| [HOJA-ESP32-HCI-Bridge](https://github.com/HandHeldLegend/HOJA-ESP32-HCI-Bridge/tree/e2e9f03fe4edaf882eceaa3e4e05a7398c9f348e) | `main` `e2e9f03` | ESP32 Bluetooth controller, GPIO36 sampling, and I²C HCI bridge |
| [NS-LIB-HID](https://github.com/HandHeldLegend/NS-LIB-HID/tree/48d1c24eeb228d6eca1634bc2abcabe083295997), [NS2-LIB-HID](https://github.com/HandHeldLegend/NS2-LIB-HID/tree/50a4b787c09687b6f10d0301aee6b5f59f2425fd) | Upstream `main` on both, pinned to `48d1c24` and `50a4b78` | Switch report and command implementations. The NS2 pin differs from upstream tip `44ad35e`. |
| [hhl-gamepad-config](https://github.com/HandHeldLegend/hhl-gamepad-config/tree/811c6e0ecba8f1e2b78ac94bfb4a18b816c93822) | `main` `811c6e0` | WebUSB configuration, diagnostics and recovery tooling |

GC-Ultimate is the only listed repository with `bt_update`. Its tip is the merge base and is 52 commits behind `master` with no unique commits. The branch introduced the legacy ESP32 baseband and Bluetooth GameCube work in `d52e3bc`, `e13e56c`, and `7ce9308`. It merged in `49aa504`. The next library update, `dea5091`, moved HOJA from `f1c02e7` to `3100f2a`. The last firmware-bearing `master` revision is `53ab428` before `da3cae9` removed `FW/`. Both historical R4K builds produced identical UF2 files using Pico SDK 1.5.1 and Arm GNU 15.3.1. Under CMake 4 the SDK's nested host tools needed `CMAKE_POLICY_VERSION_MINIMUM=3.5`. The archived manifest script expects the output at `FW/build`. The historical branches predate the modern HCI bridge, Switch 2 HID and BLE probes. See the [merge](https://github.com/HandHeldLegend/GC-Ultimate/commit/49aa504) and [firmware move](https://github.com/HandHeldLegend/GC-Ultimate/commit/da3cae9).

Development uses `hoja-device-fw/main` at `baa99ab` and its HOJA pin `faf3cad`. Commit `f209f1e` moved R4K to the HCI architecture and renamed the target to GCU 1. Commit `69217ed` selected FLOSS for the RP2040 host, and `f410892` added the HOJA bootloader. Production preserves the R4K update alias. The build uses the original nested submodule pins for TinyUSB drivers, FLOSS `02cd2e3`, Wii, SInput and the dongle library. The two personal forks retain upstream history and existing licenses. This branch pins the battery implementation in the personal HOJA library fork.

## R4K hardware and installed firmware

Read-only USB identification on December 23, 2026 found the GCU-R4K using Switch compatibility mode. Its RP2040 firmware reports `1752900969` (July 19, 2025 UTC), matching the vendor release at [`50962c4`](https://github.com/HandHeldLegend/hoja-device-fw/tree/50962c447b787b23717b80eafec799bf355ffc21/builds/gcu_r4k). Its radio reports legacy ESP32 baseband `0xA02C` (41004), matching [`59621c0`](https://github.com/HandHeldLegend/HOJA-ESP32-Baseband/tree/59621c0524c145569aa9f5d5aa21c9d4076fb9c0). The controller reports a 1,200 mAh BDT 903035 pack. Two reads of each analog, trigger and IMU calibration block agreed. The private copies are excluded from the trial package and Git. The controller and radio firmware remain at the versions read above.

The published R4K PCB uses an RP2040 with 1 MiB external flash, a BQ25180 charger with VIN and charging status, and an ESP32-PICO-MINI-02 module with ESP32-PICO-V3-02 silicon and Bluetooth 4.2 Classic and LE. The layout routes `BAT_LVL` through the 75 kΩ divider to ESP32 pad 4, GPIO36. The checked-in XML netlist is dated 2024 and describes the earlier main PCB. The July 2025 R4K PCB and both generations of R4K firmware agree on GPIO36. The physical module marking and ADC calibration have yet to be checked. [R4K PCB](https://github.com/HandHeldLegend/GC-Ultimate/blob/e276dd94d4207267c65aa9eff676fd22339c4b12/HW/Projects/Main_R4K/UGC_Main_R4K.kicad_pcb) · [Espressif module datasheet](https://documentation.espressif.com/esp32-pico-mini-02_datasheet_en.pdf) · [TI charger datasheet](https://www.ti.com/lit/ds/symlink/bq25180.pdf)

The target uses I²C1 on RP2040 GPIO22/23 at 400 kHz. On the HCI bridge, the ESP32 reports ADC-derived millivolts about once per second. The BQ25180 separately reports charging activity and good input power. The bridge uses ESP-IDF ADC calibration when available. Its existing fallback and voltage-to-charge curve need physical accuracy checks on this unit, especially while charging or under load.

## Battery candidate

The vendor Switch hook always selected external power. It also interpreted the internal 0–3 fuel-gauge levels as 1–4. The GCU 1 now uses the BQ25180 flags for power and charging and maps the ESP32 estimate to each protocol's own battery field. The Switch compatibility report carries four levels with critical below 9% to allow for the display deadband before the existing 5% shutdown threshold. The native Switch 2 GameCube report can carry 0–9. The filter takes the median of three samples, applies a three-point deadband and expires a reading after four seconds without a valid sample. A missing sample uses the protocol's existing full fallback because the wire formats lack an unknown-level value. USB-only operation may lack the ESP32 ADC stream.

The filter is used for display. Charging limits, raw voltage-to-charge conversion used by shutdown, transport selection, input and pairing logic use the existing code. Switch compatibility mode over Bluetooth is the first physical test. This unit's legacy baseband generates its own wireless reports, so the trial needs the stock HCI bridge `0xB005` as well as the candidate RP2040 UF2. The firmware already supports the native Switch 2 wired GameCube report format. The host tests verify its serialized battery field with test inputs. The presence of a battery icon for this wired mode is a physical test.

## HOME wake and pairing

The compatibility path already restores its saved Switch bond and attempts reconnect while the console is awake. Physical cycling is still required on the installed unit. Nintendo documents that a Switch 1 Pro Controller cannot wake Switch 2 with HOME, so an input-only change to compatibility mode would leave the wake problem unresolved. [Nintendo controller compatibility](https://www.nintendo.com/us/gaming-systems/switch-2/transfer-guide/)

HOJA `07ae7ac` adds native BLE in the nRF52 build path. The R4K uses an ESP32 bridge and currently has the Switch 1 wireless transport. The `HOJA_NS2_BT_PROBE` and `HOJA_NS2_BLE_PROBE` options are off. The stock native USB GameCube mode uses `HOJA_NS2_USB_PAIRING=1` and declines the wireless pairing slot. The two public reference projects document native wireless operation and a 5 ms interval, including reconnect and wake. Espressif's controller option for that interval applies to ESP32-S3/C3. The original ESP32 configuration in the installed hardware's ESP-IDF line lacks it. A stored bond and a surviving 5 ms connection on the original ESP32 remain unverified. No board modification is required for the battery trial. A vendor-supported enrollment path and radio qualification are still required for a native wireless build. [HOJA BLE change](https://github.com/HandHeldLegend/HOJA-LIB-RP2040/commit/07ae7ac) · [Community research](https://github.com/ndeadly/switch2_controller_research) · [espp reference](https://components.espressif.com/components/espp/switch2_pro) · [ESP32 controller configuration](https://docs.espressif.com/projects/esp-idf/en/v5.5.7/esp32/api-reference/kconfig-reference.html)

## Rebuild and offline evidence

Use native macOS tools, Pico SDK 2.2.0 (`a1438dff`) with TinyUSB and BTstack, CMake 4.5.1, Ninja and Arm GNU 15.3.1. The script stages build outputs under the Git directory and pins the picotool revision. The epoch below reproduces the trial's version field.

```sh
git submodule update --init --recursive
git clone --branch 2.2.0 --depth 1 https://github.com/raspberrypi/pico-sdk.git /path/to/pico-sdk
git -C /path/to/pico-sdk submodule update --init lib/tinyusb lib/btstack
PICO_SDK_PATH=/path/to/pico-sdk SOURCE_DATE_EPOCH=1798024300 scripts/build-gcu-v1.sh

cmake -S tests/gcu-switch-battery -B .git/gcu-battery-tests -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build .git/gcu-battery-tests
ctest --test-dir .git/gcu-battery-tests --output-on-failure
```

Offline results include the stock `gcu_1` build at `baa99ab`, the source revision that last published the vendor GCU 1 artifact (`ac03492`, HOJA `8bf7d26`), the experimental `gcu_1`, the wired `gcu_2s` build and all 12 FLOSS host suites. The battery tests pass interpolation, outlier and deadband behavior, and serialization through the real Switch and Switch 2 GameCube libraries. The RP2040 build reports 426,772 bytes in its application flash region and 130,976 bytes in RAM. Builds at two checkout paths produced identical trial UF2, BIN and manifest files with the recorded epoch and source path mapping. The stock HCI bridge also builds from `e2e9f03` using ESP-IDF `a4fee7a64c9` and the existing HOJA link sources. Recovery uses official release files and provenance receipts because the vendor builds differ from the local builds.

## Physical trial and recovery

Record the installed versions and retain the calibration backup before authorizing both firmware stages. In an authorized battery trial, install the trial RP2040 UF2, then use the vendor wireless updater to install stock HCI bridge `0xB005`. The migration can reset settings and requires fresh Bluetooth pairing because the ESP32 identity changes. Check several state-of-charge levels in Switch compatibility mode, USB power with and without active charge, and the low-battery indication. Cycle controller power and restart the awake console with the same bond. Compare input, rumble, motion, stick and trigger calibration, supported wired modes, latency, and idle power with their stock baselines. A separate native wireless candidate would also need repeated sleep/wake and reconnection with its own retained bond. [Hand Held Legend wireless update](https://docs.handheldlegend.com/s/portal/doc/update-the-wireless-module-esp32-vhX2Im50kN)

For rollback, the local package contains the official RP2040 image for `1752900969` and the ESP32 bootloader, partition table and app for `0xA02C`. It also contains the official current firmware for the bridge path. For the exact-version rollback after a trial, restore the legacy ESP32 files while the current RP2040 firmware can still enter module update mode. Use the targeted R4K's CH340 in update mode (ZR + Start while connecting USB) and the pinned bootloader, partition table and app at offsets `0x1000`, `0x8000` and `0x10000`. The current vendor app offers the bridge for installation, so a legacy restore needs the pinned files with Espressif's tool. Then restore `gcu_r4k.uf2` through the RP2040 ROM BOOTSEL drive according to the R4K guide. Re-read both versions and verify calibration and gameplay. The published payloads have been checked offline. Flash, readback and gameplay recovery remain physical acceptance steps. [R4K ROM recovery guide](https://docs.handheldlegend.com/s/portal/doc/flashing-guide-gc-ultimate-kickstarter-edition-3DO2Pev5EB) · [Vendor module image offsets](https://github.com/HandHeldLegend/hhl-gamepad-config/blob/811c6e0ecba8f1e2b78ac94bfb4a18b816c93822/src/sections/wireless/channels.js)
