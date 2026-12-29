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
- The USB page now also prepares selected Switch face/D-pad/shoulder/menu
  mappings, L/R analog trigger rapid/threshold parameters, motion sensitivity
  and capability-gated axis inversion. Trigger activation is hidden unless
  both physical inputs report analog travel, the fitted configuration allows
  analog use, and the existing output codes remain supported digital actions.
  Tests verify exact byte preservation, invalid-hardware rejection and the
  stateful guarded restore transaction. This remains source and simulated
  qualification; no device setting was changed.
- Full app suite after this increment: 149 core, 7 Mac and 4 Apple tests;
  four opt-in tests skipped in the ordinary run, zero failures. The three
  read-only physical USB tests were then run explicitly and passed. They
  confirmed that Switch face/D-pad mapping and IMU sensitivity decode from
  the installed configuration. The signed release Mac app built successfully.
  Representative offscreen fixtures:
  [Switch mapping](screenshots/mac-usb-switch-mapping-simulated.png) and
  [motion sensitivity](screenshots/mac-usb-motion-settings-simulated.png).
- A conservative per-mode editor now reads the nine production input profiles
  and offers digital-to-digital/D-pad remapping for each supported mode. It
  changes only one output-code byte in the 2,048-byte input block. Source
  tests cover all nine offsets, unsupported hardware, reserved HOME/Power
  inputs and invalid output codes. The installed controller's Switch, XInput,
  GameCube and Steam profile layouts decoded in a read-only test. The first
  physical test attempt revealed a test-harness USB ownership error: it tried
  to open a second connection while retaining the first. Reusing the same
  connection corrected the failure; the targeted physical read then passed.
  [Offscreen per-mode view](screenshots/mac-usb-per-mode-mapping-simulated.png)
  is synthetic, and no mapping was saved on the device.
- After the per-mode increment, the complete Swift suite passed (152 core,
  7 Mac and 4 Apple tests; four ordinary-run opt-in skips) and the signed
  macOS release bundle built. The per-mode read-only physical test initially
  failed because the test retained its first USB connection while opening a
  second for hardware details; the harness now reuses that connection, and
  the targeted physical read passed. This did not require a controller reset.
- Guided stationary IMU calibration now has a native USB route gated to the
  exact manufacturer command. The read-only USB entry and the ordinary
  settings entry reject that command. A fresh private export, exact current
  readback and detected gyro are required before the GUI offers calibration.
  The workflow validates that only firmware-defined offset bytes changed,
  reads the IMU block twice, sends SAVE_ALL once, and verifies all nine blocks
  twice. Simulated success, stale-backup, rejected reply, save failure and
  unsupported-layout cases pass. **No calibration command or save was sent to
  the physical controller.**
- Final suite after this calibration increment: 153 core, 8 Mac and 4 Apple
  tests passed with four expected opt-in skips in the ordinary run. The
  signed macOS release build also passed. No physical calibration or
  configuration write was run.
- The manufacturer one-second haptic test has its own exact USB command gate,
  hardware-capability check and response parser. A simulated motor accepts
  the command without changing any settings; a rejected acknowledgement
  fails. The app has not sent this pulse to the physical controller.
- After this source increment, 154 core, 9 Mac and 4 Apple tests passed;
  four opt-in tests were skipped in the ordinary run. The signed macOS
  release bundle built. The connected controller was not sent a motor pulse.
- Guided both-stick and both-trigger calibration now use one retained USB
  connection from Start through Finish. A separate exact-command gate accepts
  only the four manufacturer start/stop messages. The existing production
  calibration state machines reject stale backups and insufficient or unstable
  samples; stick response curves are restored before the single SAVE_ALL.
  Stateful simulated sessions passed for both controls, including stale
  backup and poor-travel failure injection. A read-only check confirmed the
  installed GCU's input blocks satisfy the calibration layout prerequisites.
  **No physical calibration start, stop or save was attempted.**
- After guided calibration integration, 156 core, 10 Mac and 4 Apple tests
  passed with four ordinary-run opt-in skips. The signed release bundle built
  successfully. No controller firmware or settings were changed.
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
