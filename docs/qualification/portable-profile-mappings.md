# Portable profile mappings (offline source qualification)

The Mac application now supports an opt-in `HJPP` version 2 export that adds
the fitted input mapping tables to the existing portable appearance and feel
preset. Version 1 remains readable and retains its original 136-byte format.
The new file does not contain a controller address, bond, calibration, profile
name or opaque input-slot bytes. The private `HJPF` archive remains the only
complete same-controller profile backup.

Version 2 is bound to the exact RP2040/ESP32 firmware pair, the public fitted
input inventory, motion and haptic capabilities, and the Wii, SNES, Joybus and
mechanical-trigger capability bits. It requires the known `0x14` input format
and matching Wii/GameCube input compatibility markers. It carries only the
validated five-byte slots of fitted controls on supported modes; absent,
unsupported, HOME and Power slots are zero in the file and retained from the
destination during import. Output codes must be in the corresponding firmware
mode catalog or explicitly unused. Output mode, static value and threshold
are bounded. The Mac merges the result into one inactive slot through the
existing backup-bound B7 restore transaction, then verifies two record reads.
A stale backup, changed firmware, changed hardware, active slot, invalid code,
reserved-slot payload or mismatched marker fails before a write.

The production C layout check asserts the 3,027-byte profile record, 979-byte
input offset, nine 180-byte mode tables and compatibility marker offsets.
Swift codec tests cover old-file compatibility, fitted mapping transfer,
reserved/absent-slot preservation, changed hardware, invalid output,
corruption and marker mismatch. A stateful simulated USB test runs both
portable formats through the real Mac restore workflow and checks the saved
inactive slot while preserving calibration, other slots and manufacturer
settings. This is source and virtual-device evidence only. No controller
settings or firmware were written. A physical Mac GUI export, import,
readback and power-cycle comparison is still required before release.

The previously packaged `1798534807` source rehearsal predates this Mac
change. Rebuild the matching application when preparing an integrated release;
the rehearsal remains marked do not install.
