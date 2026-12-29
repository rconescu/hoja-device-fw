# Native Mac configuration USB qualification, 2026-12-29

Scope: application source and non-writing USB reads. No firmware image,
settings block, pairing record, or calibration value was written. Private
settings were compared in process memory and were not logged or published.

## Exact path and result

- The Mac IOUSB inventory identified one `GCU 1` at the expected Nintendo USB
  vendor ID. The new app C bridge accepted that name, manufacturer string,
  VID/PID and vendor bulk endpoints.
- The first physical run failed on the first static read. The controller's
  TinyUSB backend pads every short logical response with zeros to a 64-byte
  USB report; the shared BLE reader correctly expects exact logical lengths.
  The USB workflow now strips only verified zero padding, leaving BLE strict.
- A repeated opt-in `PhysicalUSBReadTests` run passed the exact app transport
  and core workflow. It read RP2040 `1798534803`, ESP32 `0xB005`, hardware
  static blocks, and two identical complete passes of all nine settings
  blocks. The device-bound private backup decoded in memory.
- A separate opt-in physical test read and decoded a live raw input report.
  It did not exercise button presses or charging transitions.
- The extended read-only public hardware inventory passed on the connected
  controller: 29 populated physical input channels and six named LED groups.
  The parser covers battery capacity/parts and PMIC/fuel-gauge status codes,
  motion/vibration capability flags, Classic/BLE radio support and Wii/dongle
  flags. No device or dongle address is displayed or logged. A simulated
  inventory test rejects malformed group counts.
- The Firmware page now offers a non-writing read of the connected pair and
  matches exact RP2040/ESP32 versions against a selected owner's compatibility
  manifest. A known mismatch prevents the guided update button. Manifest
  parsing and mismatch behavior have automated tests; the complete GUI and
  installer handoff remain unverified.
- The C read-entry gate test rejects settings writes, firmware/update commands,
  unsupported static blocks and malformed request lengths. Stateful USB
  tests cover interleaved input, padded reports, corrupt padding, a torn
  second settings pass and request failure.
- A separate C settings gate now permits only bounded manufacturer block
  chunks and SAVE_ALL. The app requires a verified current archive exported
  in the same session, accepts a prior archive only for the same firmware pair
  and device MAC, rechecks the current archive before staging, reads each
  changed block back, saves once, and double-reads the final state. Stateful
  tests cover a successful restore, stale current data, corrupted staged
  readback, interrupted packet writes, rejected save and malformed save reply.
  **This write path has not been run on the physical GCU.**
- The native USB page now reuses the existing typed archive codecs for fitted
  L/R triggers, stick dead zones, response curves, snapback, haptic strength,
  base RGB mode/brightness/speed, and default wired/wireless modes. Each edit
  prepares a target archive, then requires the same fresh-backup confirmation
  and exact-state transaction. Synthetic populated and disconnected page
  screenshots render offscreen. No GUI button was used to write the GCU.
- The signed release Mac bundle builds with a SHA-256-pinned libusb 1.0.30
  source archive. The bundle includes the libusb license and macOS 14
  deployment target. Offscreen screenshots cover Hardware, Sticks,
  Diagnostics and USB pages in a disconnected state.

Reproduce the non-writing physical tests with the GCU in normal USB mode:

```sh
cd apps/HojaConfig
PKG_CONFIG_PATH="$PWD/.build/libusb-macos14/install/lib/pkgconfig" \
  GCU_LIVE_USB_READ=YES swift test --filter PhysicalUSBReadTests
```

## Limits

The physical tests invoke the same connection and reader as the app but do not
click through the native GUI or export a file. The optional BLE editor remains
unverified on the installed pair. No physical USB configuration edit, save,
power-cycle persistence, firmware installation or recovery action was tested. The
configuration input stream is not a gameplay latency measurement.
