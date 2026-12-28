# Manufacturer immediate-command admission

The HHL analog, hover and button-mapper commands now receive the original
WebUSB session from dispatch. A stale session is rejected before a command
changes live calibration or mapping state. Their immediate confirmations use
that same ticket; an old command cannot send a reply through a replacement
connection. The legacy entry points and non-WebUSB callbacks remain
available. The HHL wire format is unchanged.

## Offline evidence

- Production analog and hover handlers in the ASan/UBSan virtual controller
  reject calibration commands from an expired session and accept fresh ones
  (`test_immediate_command_session_virtual.py`).
- Compiled WebUSB regression checks stale versus fresh confirmation routing,
  including the legacy alternate-callback path (`test-webusb.sh`).
- The actual HHL app completes all 21 virtual-controller operations, including
  stick/trigger calibration, settings persistence and backup/restore. The
  virtual mapper handler is a fixture stub; the production mapper handler is
  compiled by both target builds, but its mapping behavior was not exercised
  by this new fault test.
- Ordinary and optional RP2040 builds pass with
  `SOURCE_DATE_EPOCH=1798412812`; E14 grip shutdown is OFF. GCU 1 UF2 SHA-256:
  ordinary `04b07fe16487af334ef2b1692ef4ee767b4dae62874628ee4afd838f969d7d20`,
  optional `e22f17cb2da2134bf9c4cff1e2b2ae2907027e1ad8833bf4bc27fe1e605b98ac`.
  Application flash/RAM: ordinary 433,372/131,100 bytes; optional
  466,300/137,136 bytes.

Live Bluetooth handoff, physical calibration and mapping behavior still need
device tests. A session replacement concurrent with a command that has
already passed its admission check is outside this fault test. No controller
firmware or settings were changed.

Follow-up: the virtual mapper stub has since been replaced in a separately
selected production-mapper build. The official HHL app passed 27 expanded
operations, including two mapper default commands and their readbacks. See
[mapper default qualification](mapper-default-output-types.md). The original
21-operation result above remains historical evidence for this earlier test.
