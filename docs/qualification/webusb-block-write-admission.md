# Manufacturer block-write admission

The ordinary HHL block-write packet format remains unchanged. The WebUSB
dispatcher now carries its original session into the production settings
block writer. The writer checks that session before a block slice copy or
reinitialization. A queued packet admitted before a same-port USB reconnect
cannot modify the replacement session's live configuration. The direct-call
API remains available and captures the current session at its own entry.

## Offline evidence

- Production settings/WebUSB code in the ASan/UBSan virtual controller rejects
  a stale RGB block slice, rejects the same stale dispatcher ticket, and
  accepts a freshly admitted slice (`test_block_write_session_virtual.py`).
- The compiled WebUSB dispatch and cross-core reply regression passes
  (`test-webusb.sh`).
- The actual HHL app completes all 21 virtual-controller operations,
  including calibration, backup/restore and settings persistence.
- Ordinary and optional RP2040 target builds pass with
  `SOURCE_DATE_EPOCH=1798412811`; E14 grip shutdown is OFF. GCU 1 UF2 SHA-256:
  ordinary `9a8a1ca6e82866e46cc440ed711e3920015be67a0afa2ce5fcf99c29c4925cf5`,
  optional `42b2a33e62cdb110f3f7fd8a5ef467da763695594a1ced47283c1de9c1a2eded`.
  Application flash/RAM: ordinary 432,996/131,100 bytes; optional
  465,932/137,136 bytes.

This proves rejection when the session is stale at the write check. A
simultaneous transport handoff after the final check still requires live
qualification. Other manufacturer command callbacks remain under review.
No controller firmware or settings were changed.
