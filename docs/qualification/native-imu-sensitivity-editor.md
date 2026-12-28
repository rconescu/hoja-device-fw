# Native motion-sensitivity editor qualification

The shared Mac/iPhone view now edits the manufacturer's six per-axis gyro and
accelerometer sensitivity values (50–200%) in the existing IMU block. It
requires an exported, current, device-and-firmware-bound private backup, then
uses the existing guarded settings restore: two current reads, staged block
readback, save acknowledgement and two complete final reads. The editor
changes only selected sensitivity bytes and preserves both IMU calibration
sets, the motion-disable mask, reserved bytes and the other eight blocks.

The C layout guard checks `imuConfig_s` version `0x14`, 32-byte size, the two
sensitivity offsets (14 and 17), mode-mask offset 20 and the 50–200 range
against the production header. The two focused Swift tests check exact byte
preservation, the guarded restore transition and rejection of an unknown
layout or out-of-range values. The full shared Swift suite passed 110 tests
(one optional owner-kit test skipped), and two Apple tests passed. The ad hoc
signed Mac bundle and unsigned arm64 iPhoneOS bundle built successfully.

No controller settings or firmware were written. Live HHL comparison, BLE
settings transfer, save persistence and physical motion response remain to
qualify. The official HHL motion editor remains the fallback for unsupported
block versions.
