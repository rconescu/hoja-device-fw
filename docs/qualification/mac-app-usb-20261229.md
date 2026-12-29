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
- The Firmware page now offers a non-writing read of the connected pair and
  matches exact RP2040/ESP32 versions against a selected owner's compatibility
  manifest. A known mismatch prevents the guided update button. Manifest
  parsing and mismatch behavior have automated tests; the complete GUI and
  installer handoff remain unverified.
- The C bridge test rejects settings writes, firmware/update commands,
  unsupported static blocks and malformed request lengths. Stateful USB
  tests cover interleaved input, padded reports, corrupt padding, a torn
  second settings pass and request failure.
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

The tests invoke the same connection and reader as the app but do not click
through the native GUI or export a file. The optional BLE editor remains
unverified on the installed pair. No USB configuration edit, save, power-cycle
persistence, firmware installation or recovery action was tested. The
configuration input stream is not a gameplay latency measurement.
