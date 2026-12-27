# Reproduce the offline tests

Build firmware with the source and dependencies in the package's **source-revisions.json**. Use Pico SDK 2.2.0 with TinyUSB and BTstack initialized, ARM GNU 15.3.Rel2 and the pinned picotool revision. From the root of a clean recursive checkout run:

```sh
PICO_SDK_PATH=/path/to/pico-sdk-2.2.0 SOURCE_DATE_EPOCH=1798035900 sh scripts/build-gcu-v1.sh
```

Compare the generated UF2, BIN and manifest with the same files under **rp2040** in the integrated archive. For this qualification the build was repeated in a second clean recursive checkout.

Run the tests separately from any attached controller:

- **Firmware settings and bounds:** `sh tests/gcu-qualification/test-webusb.sh` with Apple Clang.
- **Battery and HLINK:** configure `tests/gcu-switch-battery` with CMake and run CTest. The qualification build used Clang with AddressSanitizer and UndefinedBehaviorSanitizer.
- **FLOSS:** configure `library/HOJA-LIB-RP2040/external/floss` with its host tests and run CTest. The existing synthetic-peer scenarios cover compatibility persistence and reconnect.
- **Recovery mock tests:** `cd recovery && python3 -m unittest -v test_recovery`.
- **Official application:** pass the checkout of HHL Gamepad Config at `811c6e0ecba8f1e2b78ac94bfb4a18b816c93822`, the full path to `playwright-core/index.mjs` (1.66.1), the Chrome binary followed by build number and candidate artifact directory (for PICOBOOT tests) to `node tests/gcu-qualification/official-app.mjs`. Its temporary browser context blocks outside network requests and supplies explicit update manifests. The app starts its own local test server. Regenerate the app layout in a disposable copy with `HOJA_LIB=/path/to/library/HOJA-LIB-RP2040 npm run sync`, compare layout sections aside from source provenance and run `npm test` in that copy.
- **Official wireless updater:** pass vendor checkout, Playwright entry, Chrome path, esp-emu executable, esp-emu config, merged original ESP32 flash image and stock bridge image folder to **node tests/gcu-qualification/official-esp.mjs**. It intercepts USB and uses an isolated loopback UART and a disposable flash image.
- **RP2040 single-core:** pass the full paths to `rp2040js/dist/esm/index.js` (1.4.4), the B1 ROM module and the SRAM helper UF2 to `node tests/gcu-qualification/rp2040.mjs`. Optional UF2s are passed as `0x100=/path/to/firmware.uf2` for stage 2 vectors or `0x8100=/path/to/gcu_1.uf2` for the separate GCU 1 application vectors.
- **RP2040 dual-core:** pass the built module `rp2350js/dist/esm/index.js` at revision `2e47e16c3bc39eeeab9f6ec84696b377accdd9c6`, then UF2 paths or `erased` to `node tests/gcu-qualification/rp2040-dual.mjs`. This run is observational and prints the termination status for every image.
- **ESP32 ROM:** use esptool 4.14.0 and esp-emu 1.6.0. Pass the ESP emulator binary, an emulator config containing `{"autoupdate":false}`, the original radio image folder and a merged B005 flash image to `tests/gcu-qualification/esp-rom.py`. The merged stock image uses the three verified blobs at `0x1000`, `0x8000` and `0x10000`. The test only uses a disposable image and loopback serial. Add **--ch340-tools** followed by the extracted kit's tools directory and **--exact-kit** to run the packaged recovery CLI and serial entry point with modeled CH340 endpoints. Use the same kit's original radio image directory and bundled Python.
- **Closed-case CH340 reset:** pass the esp-emu executable, config, merged B005 image, recovery-kit directory and packaged `tools/gcu-ch340-auto.py` to `tests/gcu-qualification/esp-auto-rom.py` using the kit's bundled Python. This checks esptool's DTR/RTS USB requests and a non-writing ESP32 ROM flash-ID response against a disposable image. The emulator preselects ROM mode; it does not test the physical USB mux or reset wiring.
- **Offline macOS kit:** extract the archive to a clean directory and run `Recover.command --self-test` with network denied. The test verifies all payloads and loads the bundled dependencies without opening a USB device. With the private calibration folder alongside the extracted kit it also verifies the backup hashes and layout.
- **Power and standalone diagnostic:** run `sh tests/gcu-qualification/test-power.sh`. Build `recovery/ram-standby` with CMake, the pinned Pico SDK, picotool and ARM GNU. Pass the rp2350js module, its `bootroms/bootrom-rp2040-b1.js`, and the helper's UF2 and ELF to `node tests/gcu-qualification/rp2040-standby.mjs`. The check runs Thumb against modeled GPIO, timers, clocks and I²C. It stubs serial output and observes the firmware's own reboot call. Run `test_launch` and `test_diagnose` with the extracted kit's bundled Python in its `tools` directory.
- **HLINK defensive fuzzing:** compile `tests/gcu-qualification/hlink-fuzz.c` and the firmware's `src/drivers/bluetooth/hlink.c` with LLVM `-fsanitize=fuzzer,address,undefined`, using the library include directory. Start with a corpus containing one 128-byte zero file, then run `-seed=4242 -runs=150000 -max_len=1024`. The fixture forms ordinary peer sessions and tests malformed frames with valid and invalid checksums. It has no radio or external device access.

Source changes and test harnesses are under the personal forks. Every real processor operation remains outside the automated test scripts.
