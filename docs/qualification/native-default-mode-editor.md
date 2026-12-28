# Native wired and battery startup defaults

This is an application-only enhancement. It does not alter the controller,
the installed `1798360006 / 0xB005` firmware pair or the HHL configuration
protocol. The official HHL app remains available.

The native Mac and iPhone views now expose separate wired and battery default
operating modes from the existing HHL `gamepadConfig_s` v`0x14` block. The
shared codec checks the version, split-default marker and allowed transport
combinations before showing an editor. It changes only bytes 1 and 45 of the
64-byte gamepad block, preserving the device identity, host pairing records,
colors, automatic mode order, configuration and calibration bytes. An
unsupported or unfamiliar layout stops the edit instead of guessing.

As with the existing haptic and analog editors, the owner first exports a
current private, device- and firmware-bound nine-block backup. The edit uses
the existing guarded restore: two matching preflight reads, staged block
readback, manufacturer Save All acknowledgement, and two complete post-save
reads. The view invalidates its editable snapshot after the transaction.
Startup defaults take effect on the next controller boot. Changing the battery
default away from Switch/Auto can change Switch 2 wake selection, so the view
warns before save. This source work does not exercise a real startup or prove
live manufacturer app interoperability.

The C layout guard compiled against the production GCU-R4K headers and checked
the block version, size, field offsets and all report-format codes. Two
focused Swift tests passed, including unchanged-byte preservation, guarded
restore, unknown-layout rejection and unsupported transport rejection. The
complete Swift suite passed 104 Core tests with one optional owner-local kit
skip and two Apple tests. Both app products compiled for the Mac host. The
ad hoc signed Mac release bundle passed plist and signature checks, and the
unsigned arm64 iPhoneOS SDK release bundle passed its plist and binary checks.
Neither app bundle was installed or connected to the GCU for this editor.

Physical acceptance remains: verify actual default boot behavior in wired and
battery modes, confirm a saved Switch/Auto default retains Switch 2 wake and
gameplay reconnection, power-cycle for persistence, and compare the same block
in the official HHL app. No firmware flash is needed to test the editor, but
any owner settings write should first have a fresh private backup.
