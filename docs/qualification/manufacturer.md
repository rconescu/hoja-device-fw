# HHL Gamepad Config compatibility

Official application revision **811c6e0ecba8f1e2b78ac94bfb4a18b816c93822** ran in a clean headless Chrome profile. The harness uses the official session, device, backup, manifest and wireless update modules. It replaces the controller's WebUSB device with a scripted endpoint. The browser test covers the app side of the interface and uses a separate PICOBOOT flash fixture for the RP2040 updater. The official CH340 WebUSB transport and bundled esptool-js also completed the wireless migration through mocked USB endpoints backed by the ESP32 ROM emulator. A separate sanitizer test executes the firmware C dispatcher and settings serializer. These tests do not claim a live browser-to-target-binary link. [Official app](https://hoja.handheldlegend.com/) · [Browser harness](../../tests/gcu-qualification/official-app.mjs) · [Firmware C test](../../tests/gcu-qualification/webusb.c)

The vendor's generated layout points at library revision **5f76d3b**. The vendor test reports a stale generated file when pointed at the custom library. Regeneration in a temporary copy and comparison of every ABI section showed the same blocks, commands, structures, enums and defines. Only revision provenance changed. The stock application's fixture suite then passed when run against a clean copy of that generated layout. The browser test always used the original pinned app files.

| Operation | Offline evidence | Physical check |
| --- | --- | --- |
| Controller recognition | Official USB filter accepted the compatibility ID. Actual client opened the emulated bulk interface and decoded all 17 settings and static blocks. | USB permissions and mode-specific descriptors on macOS. |
| Firmware version recognition | Actual client and session decoded the candidate's version and vendor URLs. | Reported strings and actual version. |
| Wireless module recognition | Actual app classified A02C as legacy and B005 as HCI. It offered migration only with HCI-capable RP2040 metadata. | Version reads over the board I²C link. |
| Stick calibration | Real app sent start/stop, edited center data and read it back. | Calibration results, range, wear and center stability. |
| Trigger calibration | Real app read and wrote the hover calibration field. | Sensor motion and calibration sequence. |
| IMU calibration | Real app sent the command and round-tripped the three-axis sensitivity field. | Actual bias capture. |
| Button mappings | Real app edited a Switch mapping and read back the serialized slot. | Test mapped action in each controller mode. |
| Dead zones, analog scaling | Real client round-tripped both settings. | Input response. |
| Gateplate configuration | Real client round-tripped a gate angle. | Sweep on the physical gate. |
| RGB and haptics | Real client round-tripped settings and requested a haptic test. | Light output and actuator behavior. |
| Default operating modes | Real client round-tripped the default-mode field. | Correct startup mode with and without USB. |
| Profile management | Real client listed, renamed, copied and switched synthetic profiles. | RP2040 flash persistence across power loss. |
| Save, persistence, restore | Real client acknowledged save and reconnected after a fixture power cycle. Missing save ACK surfaced as failure. | Physical saved state and interrupted saves. |
| Calibration backup and restoration | Official export, import planning, restore and save executed with synthetic calibration. Standalone legacy restore was tested separately against mock USB. | Physical verification on matching firmware/calibration layouts. |
| RP2040 update | The updater offered a synthetic newer upstream manifest. Its PICOBOOT implementation wrote the exact candidate, verified readback and rebooted the fixture. A corrupt readback prevented reboot. | Vendor updater write, reboot and post-update config migration. |
| Wireless update | Actual app selected the bridge channel, checked migration prerequisites and wrote all three exact stock B005 regions to emulated ESP32 flash through its actual wireless updater. | Actual browser serial permission, reset timing and write. The standalone original-image ROM restoration was independently emulated. |
| Reset and recovery | Actual app sent reset-all mappings, and its Start fresh flow erased only the 17 modeled HOJA settings and staging sectors. The independent owner kit offers restoration of the original firmware and calibration. | Confirm reset semantics and recovery on the R4K. |

The candidate deliberately retains the vendor manifest and UF2 URLs to preserve the ordinary update path. A future newer upstream manifest can offer an update that reinstalls stock firmware, and an explicit stock reinstall can overwrite the custom firmware. Keep the offline archives and backups before accepting a firmware update. The browser test used synthetic manifests and wrote only to an in-memory flash fixture. [Vendor updater](https://github.com/HandHeldLegend/hhl-gamepad-config/blob/811c6e0ecba8f1e2b78ac94bfb4a18b816c93822/src/firmware/updater.js)

[Wireless updater harness](../../tests/gcu-qualification/official-esp.mjs) · [Official CH340 transport](https://github.com/HandHeldLegend/hhl-gamepad-config/blob/811c6e0ecba8f1e2b78ac94bfb4a18b816c93822/src/sections/wireless/ch340-port.js)
