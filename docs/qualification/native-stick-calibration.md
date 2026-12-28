# Native stick calibration, source qualification

The native Mac and iPhone configuration views now use the manufacturer's
existing analog calibration commands. The owner exports a fresh, private,
device-bound `.hjb2` backup first. The transaction re-reads all nine blocks
twice and requires exact equality with that archive before starting.

With both sticks resting at center, the app sends analog `CALIBRATE_START`
`[04, 02, 01, FF]` and requires `[04, 02, 01, 01]`. The owner slowly rolls
each stick along the outer gate about three times, then selects Finish. The
app sends `CALIBRATE_STOP` `[04, 02, 02, FF]` and requires its successful
reply. It reads the 1024-byte analog block twice and checks every enabled
angle slot on both sticks exceeds the firmware's 400-count completion
threshold. It rejects nonfinite distances, a changed inversion setting,
unknown layouts, unexpected changed fields or disagreeing readbacks.

The manufacturer calibration command resets both user-adjustable response
curves to linear. If either curve was nondefault, the native transaction
rewrites the verified calibrated analog block with the **original curve
bytes** before saving. It requires a staged block readback to match, sends
the ordinary `SAVE_ALL` command once, requires its success reply and reads
all nine blocks twice. All final settings must match the original archive
except for the checked stick centers, distances and calibration flag. The
original response curves, deadzones, inversion and other settings are
preserved. An abandoned sampling session times out after 120 seconds. Any
uncertainty stops writes; the owner must power cycle before gameplay and
compare current settings with the exported backup before trying again.

Three focused Core tests cover successful calibration with nondefault curve
preservation, the default curve path, stale or bad command responses,
insufficient travel, changed inversion, unexpected bytes and disagreeing
readbacks. The full 123-test Core suite passed with one optional owner-kit
skip, the two Apple tests passed, and both release app bundles built.
The repeatable
[`test-stick-calibration-layout.sh`](../../tests/gcu-qualification/test-stick-calibration-layout.sh)
passes against the pinned production C layout and command values. The HHL
virtual controller previously exercised the production analog calibration
handlers. Live Bluetooth callback timing, actual stick feel and centering,
power-cycle persistence and coexistence with a live HHL session remain
unverified. No firmware or controller settings were changed.
