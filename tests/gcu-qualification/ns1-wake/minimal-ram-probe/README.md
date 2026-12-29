# ESP32 RAM probe size experiment

This isolated ESP-IDF project initializes the stock BTDM controller, reads
only whether three controller state pointers are present, and then disables
the controller. It has no wake transmitter, pairing operation, flash write,
or dependency on private device data. **It does not link into a RAM image and
must not be loaded or flashed.**

The project uses the pinned ESP-IDF 5.5.7 checkout and `idf_target=esp32` in
the CMake cache. `CONFIG_APP_BUILD_TYPE_RAM` and
`CONFIG_APP_BUILD_TYPE_PURE_RAM_APP` place the application in internal RAM.
The 2026-12-28 offline link failed with `.iram0.text` at `0x47a32` bytes in a
`0x20000` byte IRAM region, overflowing by 168,844 bytes. The ignored local
build log is `.git/qualification/ns1-minimal-ram-20261228/build2.log`, SHA-256
`4d682705806ed4711ad12603622eb60787bba2970910a752fabd1f453a8c666e`.

This result rules out this straightforward ESP-IDF BTDM initialization as a
RAM-only diagnostic on the original ESP32. It does not rule out a custom
smaller controller probe, an application-resident diagnostic in a future
authorized ESP32 build, or Switch 1 wake on the radio hardware. Do not repeat
the same build without a changed memory or controller architecture.
