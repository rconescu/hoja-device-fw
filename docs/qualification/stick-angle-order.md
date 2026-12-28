# Calibrated stick-notch ordering

The production RP2040 stick initializer says its enabled slots are sorted by
physical `in_angle`, and `_joy_find_bracketing_indices_fast` walks adjacent
slots under that assumption. Its comparator instead used `out_angle`. A
custom angle map with two differently aligned output notches could therefore
make the lookup interpolate between the wrong physical calibration points.
This affects source behavior; no such error has been measured on the owner's
installed controller.

The comparator now uses `in_angle`. A sanitizer-backed test extracts the
production normalizer, comparator, partition/sort and bracket lookup. With
physical notches 0°, 90°, 180° and 270°, and crossed 90°/180° output spokes,
it verifies the 135° physical wedge and the 315° wraparound wedge. The same
test fails on the prior library commit `7c5d14f` at the ordering assertion.
The existing C layout check passes. Default and opt-in secure RP2040 targets
built at epoch `1798412810`, with UF2 SHA-256 values
`64ebd5b762f1f24dd6afd0786d5fa08f18c1b76320d56827e1f825158398c26e`
and `c5f65473c924f09960ac6aad6272abb4535799cdca1ff22b1aa94eb56ae342ec`.
Their application FLASH/RAM usage remains 433,236/131,228 and
442,892/131,560 bytes.

This is extracted production-function execution, not full firmware or physical
stick travel. Before release, compare default and custom angle maps on real
sticks, including a deliberate off-axis notch, and recheck joystick
calibration, manufacturer angle-map editing and supported controller modes.
An arbitrary nonmonotonic output map can still create a long interpolation
arc; the native app does not yet offer an angle-map editor. The installed pair
and private calibration were unchanged.
