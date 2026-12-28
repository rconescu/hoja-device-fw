# Manufacturer calibration command admission

The original HHL configuration wire protocol is unchanged. The WebUSB
dispatcher now passes its admitted sink session to the production IMU
calibration and haptic test handlers. A command whose session has already
been replaced cannot start either operation. A command admitted on the
current session retains that session for its delayed confirmation, so a
disconnect or reconnect does not deliver the old result to a new client.
The legacy direct-call entry points remain available and capture the current
session themselves.

## Qualification

- The source-extracted production haptic command/task fixture passes its
  stale-admission, reconnect, current-session and non-WebUSB callback cases
  under ASan/UBSan (`test-haptic-session.sh`).
- The production-code IMU virtual fixture passes three delayed-reply cases,
  including a stale command that leaves the calibration block unchanged after
  simulated IMU ticks (`test_imu_session_virtual.py`).
- Compiled WebUSB dispatch, session replies and deferred queue pass
  (`test-webusb.sh`).
- The actual HHL application completes all 21 virtual-controller operations,
  including IMU and trigger calibration, settings persistence and recovery
  faults (`official-virtual.mjs`). The virtual haptic handler is a fixture
  stub; the separate haptic source fixture covers its production command path.
- Both ordinary and optional RP2040 target variants build with
  `SOURCE_DATE_EPOCH=1798412810`; optional `GCU_GRIP_SHUTDOWN` is OFF.
  Ordinary GCU 1 UF2 SHA-256:
  `ce9fb3ae26d889724e38004911ebaa6b082661fb7bb46a6c23a1b57c55f0e6c3`.
  Optional GCU 1 UF2 SHA-256:
  `3791d530f3417820eca84061e1019f9a513ee2108bfecb9304d524b31db3a0a1`.
  Ordinary application flash/RAM: 432,940/131,100 bytes; optional:
  465,868/137,136 bytes.

This qualifies stale admission and delayed reply ownership offline. It does
not prove live Bluetooth handoff timing, physical calibration quality, or
that an operation already started before disconnect will be canceled.
Other manufacturer command handlers and block writes still require an
ownership review. No controller firmware or settings were changed.
