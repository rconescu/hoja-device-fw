# Manufacturer mapper default output types

The production `_mapper_set_defaults` helper accepted `uint8_t *` although
every caller passes a `mapper_output_type_t[]`. On the target compiler that
enum uses four bytes, so indexing the array as bytes read a different output
type. A joystick mapped to a Switch stick output could receive default mode
zero instead of the required analog pass-through mode. This affects the
manufacturer DEFAULT commands and initialization of a missing or old mapping
record. It does not change the saved configuration format.

The helper now accepts `const mapper_output_type_t *`. The virtual controller
can optionally link the production mapper instead of its previous stub.
Its fault test proves that a stale WebUSB session cannot reset the owner's
mapping and that a fresh Switch default sets joystick, D-pad and digital
output modes to pass-through, threshold and ordinary digital respectively.
It also checks GameCube analog-trigger pass-through.
The previous source failed the fresh-output assertion; the corrected source
passes under ASan/UBSan. The unchanged virtual calibration test and compiled
WebUSB regression also pass. A default RP2040 target build passes with the
Change Grip/Order candidate OFF. A combined turbo, face-sequence and RGB
target build also passes with that candidate OFF. Both use pinned Pico SDK
2.2.0 and `SOURCE_DATE_EPOCH=1798412812`; these are ignored build outputs,
not deployment packages.

This is an uninstalled source correction. Physical manufacturer mapper
round trips, reboot persistence, all controller modes and game feel remain
release checks. It does not alter the protected installed firmware pair.
