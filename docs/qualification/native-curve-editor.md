# Native joystick response curves: offline qualification

The Mac and iPhone configuration apps can now edit the manufacturer's existing
left and right joystick response curves. This is an app-only change; the
installed `1798360006 / 0xB005` firmware pair is unchanged. The pinned HHL app
already supports this setting, and remains the physically established editor.

In analog block `0x13`, `l_exp_scaler` and `r_exp_scaler` occupy bytes 696 and
697. Firmware constants and the HHL editor encode exponent hundredths
`50...300` as `1...251`, with `51` meaning linear `1.00`. Unset `0` or `0xff`
is displayed as linear. An unchanged stick keeps its exact original byte,
including an unset marker. Values `252...254` and unknown block versions are
refused rather than reinterpreted. Calibration and other manufacturer settings
remain byte identical in the generated target archive.

The owner must export a current, bound private backup before loading curves.
An explicit confirmation passes only the changed analog block to the existing
guarded restore transaction: two current reads before writing, a staged analog
readback, the manufacturer SAVE_ALL acknowledgement, and two final reads of
all nine blocks. A disconnected or uncertain save requires a fresh read; the
app does not retry automatically. The backup stays private and the independent
recovery kit remains available.

Offline evidence at this source checkpoint:

- Production C layout assertions pass for block version, size, offsets and
  exponent constants.
- Four focused Swift analog tests pass, including boundary values, unset-byte
  preservation, unknown-value refusal, and the guarded restore progression.
- Seven production-handler virtual-flash tests pass; the curve test stages a
  single changed curve byte, receives SAVE_ALL acknowledgement, reboots the
  virtual controller and confirms persistence and unchanged calibration.
- The full Swift suite passes: 88 Core tests (one owner-local skip), two Apple
  tests. Both Mac and unsigned iPhone release app bundles build.

The native UI has not been used with a physical GCU. Live BLE export/edit,
actual flash persistence, calibration consistency and an official HHL round
trip remain physical acceptance tasks. This result does not qualify the
new authenticated BLE service or imply that the app is ready for ordinary
configuration use.
