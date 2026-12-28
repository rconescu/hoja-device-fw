# Native notch snap-width editor

The shared Mac/iPhone view now edits one enabled HHL analog notch's angular
snap width at 0.1° display steps. It requires a current, exported device-bound
private settings backup. The core decoder accepts analog v0x13 only when
calibration is set and **both** sticks have at least eight enabled, contiguous
slots ordered by both physical input and output angle. That restriction keeps
the analog block stable under the installed output-angle sort and the corrected
source input-angle sort. Custom maps outside it remain available in the
official HHL editor.

The encoder preserves every field except the selected slot's four-byte
`deadzone` float. Leaving its displayed value unchanged preserves the exact
original bytes, including values between display steps. The app reuses its
guarded manufacturer restore: two complete preflight reads, staged analog
readback, SAVE_ALL acknowledgement, then two complete final reads. A changed
side, slot, backup or controller state prevents the write from starting. The
editor does not change notch positions, output directions or calibration
distances.

Two focused core tests cover exact-byte preservation, selected-slot edit and
restore, unsupported layouts, damaged values, a reordered opposite stick and
invalid ranges. The C layout assertion pins the 21-byte slot and field offsets.
After the last change, 126 Swift Core and two Apple tests passed with no skip;
Mac and unsigned iPhone release bundles built. The official HHL wire handler
was not changed for this editor; its preceding 21-operation virtual app suite
remains applicable. Actual Bluetooth exchange, physical stick feel,
manufacturer coexistence and persistence after power cycling still require
physical validation. No controller firmware or settings were changed.

The subsequent source-only combined RP2040 build enabled power-on wake,
automatic host routing, RGB rules, turbo, face sequences, saved-profile
snapshot/restore and secure configuration with its pinned FLOSS patches. It
kept `GCU_GRIP_SHUTDOWN=OFF`. The target linked at 474,700 application FLASH
bytes and 137,476 RAM bytes; its UF2 SHA-256 was
`9c143ec2daaba58f80f4a3005e2692466affdbba885967cd9c5d89e318fb2bd2`.
This checks coexistence at compile/link time only. It is not a deployment
image and does not validate live multi-host, encrypted BLE or E14 behavior.
