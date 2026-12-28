# Native joystick deadzone editor: offline qualification

The Mac and iPhone apps now offer left/right center and edge deadzones in the
manufacturer's existing analog settings block. The editor reuses the bound,
twice-read nine-block private backup and `HojaConfigurationRestore`; it adds
no firmware command, storage record or calibration format. The current
installed firmware does not change unless an owner later uses this app to
write settings.

The four 16-bit little-endian fields are at offsets 682, 684, 688 and 690
of `analogConfig_s` version `0x13`. Those offsets match the pinned official
HHL layout. The app accepts 0–48% per field in 0.1% steps, matching the HHL
editor for a stick radius of 2048. It refuses another analog version or
out-of-range existing values. When a displayed tenth of a percent is
untouched, its original raw bytes are preserved even if the raw value lies
between displayed steps. All other
analog bytes, calibration, pairing settings and manufacturer blocks remain
byte-for-byte identical in the generated target archive.

The owner must first export the current bound private backup. The app then
loads its displayed values from that exact archive and, after explicit
confirmation, passes a one-block target to the existing restore transaction.
That transaction re-reads the current settings twice before any write,
checks the staged analog block, requires the manufacturer's SAVE_ALL reply,
and verifies all nine final blocks twice. A failed or uncertain write requires
a fresh read; the app does not retry it automatically. The independent owner
recovery package remains the recovery path.

Offline checks at the source checkpoint:

- `test-analog-deadzone-layout.sh` compiled assertions against the production
  C layout for version, block size and all four offsets.
- The Swift tests passed target-archive byte preservation, no-op identity,
  0.1% manufacturer rounding, invalid layout/range refusal and the guarded restore
  progression for one changed analog block.
- A production WebUSB/settings/profile-store virtual-flash test staged a
  center-deadzone change, read the live analog block before SAVE_ALL, required
  the save acknowledgement, restarted the virtual controller and read the
  changed value back. All other analog bytes, including calibration, matched
  the original block.
- `swift test --package-path apps/HojaConfig` passed 89 core tests (one
  owner-local package test skipped) and two Apple tests.
- Both release products built. `build-mac-app.sh` produced an ad hoc signed
  `.app` and verified its plist and code signature; `build-ios-app.sh` produced
  an unsigned arm64 iPhone `.app` with a valid plist. The iPhone bundle still
  needs owner provisioning and live-device qualification.

The pinned official HHL app already provides these deadzone fields; its
21-operation production-handler virtual-controller check passed before this
app-only change. This new native UI has not been used against a physical GCU,
and the legacy HHL BLE token transport is not an encrypted security boundary.
Live backup export, one edit, power-cycle persistence, calibration consistency
and HHL round trip still require separate physical qualification.
