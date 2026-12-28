# Guarded host control over experimental secure BLE

The opt-in secure BLE WebUSB gate now admits `0xB2` version-1 host-control
requests only when both host metadata and host control are compiled in.
Every slot edit must include the six-byte address read from that slot;
selecting automatic mode has no slot and remains the sole four-byte form.
The shorter legacy confirm/profile/select forms are rejected before the
settings task. This does not change the established USB host-control command
or the manufacturer's HHL characteristic. Pairing keys are never sent.

The shared Swift codec applies the same bounded rule to raw packets. It
accepts the guarded constructors for selection, classification, profile,
clear-classification and priority, and rejects unguarded or malformed edits.
The production secure GATT callback fixture passed ASan/UBSan for these gates,
an unguarded write refused without consuming a command sequence, and a
guarded selection carried through the sequenced response/ACK route. Its
WebUSB handler is a stub; the production queued host-control handler and
virtual flash are qualified separately. The complete Swift suite passed 83
core tests (one owner-local skip) and two Apple tests.

An opt-in RP2040 target with both host flags, secure configuration, RGB,
turbo, face sequences and the pinned Classic/LE bond, SMP snapshot and ATT
MTU patches linked at `SOURCE_DATE_EPOCH=1798412810`:

- GCU 1 UF2 SHA-256: `7e6fa726a6a87f6c9191d15cfc9f06b7e5cf91ae35c39dfc4023ef378acfce52`
- GCU 1 BIN SHA-256: `44be1a3fad8af70f05d6b2eca50a48e4eaea146b8f94e31e3236a69138fe8508`
- Linker estimate: 456,020 bytes application flash; 132,344 bytes RAM.

The source-only build is under `.git/qualification/secure-host-control`. No
native-app host edit is routed through this service yet. The ordinary app
still uses the legacy token channel, and the experimental service has not
passed physical pairing, HHL coexistence, host persistence or Switch 2
wake/gameplay tests. Do not install this build as a release candidate or
claim an authenticated host-management workflow from this protocol gate.
