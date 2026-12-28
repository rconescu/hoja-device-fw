# Native IMU calibration, source qualification

The Mac and iPhone configuration views now offer the manufacturer's existing
IMU calibration command through the explicitly opened HOJA configuration
session. This adds no firmware command, radio advertisement or new settings
format. The official HHL app remains available.

The owner must first export a fresh private, device-bound `.hjb2` active
settings backup. The native transaction reads all nine settings blocks twice
and requires exact equality with that exported backup before sending
`[04, 05, 01, FF]` (IMU `CALIBRATE_START`). It waits for the delayed successful
reply `[04, 05, 01, 01]`, reads the 32-byte IMU block twice, and accepts changes
only to the two three-byte gyro offset fields of the known v`0x14` layout.
It then sends the ordinary manufacturer `SAVE_ALL` command, requires its
success reply and reads all nine blocks twice. The final bytes must match the
original backup except for those six offset bytes. A timeout, rejection,
disconnect, unexpected byte change or uncertain write stops the transaction;
the app does not retry a write automatically. The owner must reconnect and
compare with the exported private backup before trying again.

The new core transaction has four focused passing cases: successful command,
save and full readback; stale preflight and command failure; forbidden IMU
change and disagreeing offset reads; failed save and mismatching final blocks.
The full 116-test Core suite passed with one optional owner-kit skip, the two
Apple tests passed, and the ad hoc signed Mac and unsigned arm64 iPhoneOS
release bundles built. These compile the native orchestration but do not
simulate CoreBluetooth callback scheduling.
The official HHL virtual-controller suite previously exercised the same
production `imu_config_cmd` handler with modeled successful and failed sensor
samples. The native CoreBluetooth exchange has **not** been exercised against
the physical GCU. Target calibration quality, saved persistence after a real
power cycle, and interaction with a live HHL session remain unverified.

No firmware or controller settings were changed during this source work.
