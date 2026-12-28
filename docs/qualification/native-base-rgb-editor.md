# Native manufacturer RGB editor

This is an application-only enhancement. The controller's installed
`1798360006 / 0xB005` pair, its settings and the HHL configuration protocol
were not changed. The official HHL app remains available.

Both native views now offer the manufacturer's base RGB animation, 300–5000 ms
speed, brightness and idle glow from `rgbConfig_s` v`0x12`. The reserved
Breathe mode is not exposed. This is separate from the optional GCU
advanced RGB rule record. The shared codec rejects unknown block versions,
out-of-range speed/brightness and invalid idle-glow flags. It changes only the
selected mode, speed, brightness and idle-glow bytes. Palette, reserved bytes
and every other configuration/calibration block remain
byte-for-byte intact. The native view requires a current exported private
nine-block backup and disables a no-op save. The existing guarded restore
double-reads the device, verifies the staged write and manufacturer Save All
reply, then double-reads all nine blocks after save. A failed or incomplete
transaction requires a fresh read before another edit.

The C layout guard compiled against the production GCU-R4K header and
verified block version, size, field offsets, mode codes and maximum brightness. Two
focused Swift tests passed, including byte preservation, full guarded restore
and invalid-layout rejection. The full Swift suite passed 106 Core tests with
one optional owner-local kit skip, plus two Apple tests. The ad hoc signed
Mac release bundle passed signature/plist checks; the unsigned arm64 iPhoneOS
SDK release bundle passed its binary/plist checks. Neither app was installed
or connected to the controller for this editor. HHL virtual-app testing was
not repeated because this change adds no firmware command or block layout.

Physical acceptance remains: export a fresh private settings backup, change
animation, speed, brightness and idle glow on a qualified build, compare the same block with
the official HHL app, power-cycle for persistence, and measure LED current
and input timing if advanced RGB rules are enabled. iPhone signing and live
Bluetooth behavior remain unverified.
