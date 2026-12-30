# Optional disconnected battery timeout: offline qualification

The GCU-R4K source adds a default-off `GID2` extension to the existing 11-byte
manufacturer gamepad reserved field. It does **not** allocate another flash
record sector. Bytes 0–7 retain the `GID1` lighting-idle timer and complement;
bytes 8–9 hold an optional disconnected timeout in minutes and its complement,
and byte 10 is zero. Valid values are off, 5, 10, 20 and 30 minutes. Invalid,
foreign or older `GID1` data disables this optional ship timer. `GID1` remains
fully readable and editable. The public static device marker is `GID2` only
when the build flag `GCU_DISCONNECT_TIMEOUT=ON` is set. Other builds keep
`GID1` and the original policy.

The production task starts timing only when the transport reports idle, PMIC
initialization completed and the cached PMIC status says battery power. User
input, a connected transport, external power and a failed/unknown PMIC state
reset or prevent the timer. At expiry, one fresh bounded PMIC read must again
confirm battery power before the ordinary `hoja_deinit(hoja_shutdown)` path is
requested. The original console sleep, manual Power, low-battery protection
and powered-standby paths are unchanged. There is no timer work on the input
report path; the idle task already runs once per second. The Mac control uses
the existing private backup, guarded manufacturer-block save and readback.

Offline results on 2026-12-30:

- C marker/layout and valid/invalid policy cases passed.
- The production idle task passed ASan/UBSan cases for inactivity, input
  reset, reconnect, external power, failed PMIC confirmation, disabled
  policy and uninitialized PMIC.
- Focused Swift core/USB and offscreen Mac rendering tests passed, including
  GID1-to-GID2 upgrade, invalid complement rejection, guarded save and a
  simulated restart readback. The release Mac executable built; the local
  Homebrew libusb dylib still carries its previously documented macOS 26
  deployment-target warning, so this is not proof of a portable macOS 14 app.
- The pinned official HHL Gamepad Config browser session passed its 27
  production-handler virtual operations with `GCU_VIRTUAL_DISCONNECT_TIMEOUT=1`
  and the other optional records enabled. A non-default `GID2` 10-minute
  policy survived calibration, backup restore, 64 saves across record-pool
  wrap and process restart byte-for-byte. This is not a live USB app test.
- Two separate full-option RP2040 source builds, including the installed
  diagnostic trace source, matched: BIN SHA-256
  `f16d6bab33e3847f068e5a989599369007178592bbb551d4488e56adfa5ca069`,
  UF2 SHA-256
  `8d3ea581184305fbe3db05baecb38635006f63060719a2b0a1d5dccea6243063`.
  Linker usage was 495,820 / 978,944 B application FLASH and
  139,748 / 262,144 B primary RAM. The closed-case entry-symbol check passed.

The saved `GID2` field is a source-only extension. A physical session still
must measure actual disconnected shutoff timing, PMIC/external-power behavior,
input responsiveness near expiry, and manufacturer-app persistence. The
integrated image is **not** an approved deployment candidate. The installed
`1798534805 / 0xB005` pair and private settings were not changed. This
extension does not configure powered standby or prove battery-current savings.
