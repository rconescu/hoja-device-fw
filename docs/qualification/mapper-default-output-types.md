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
The same production handler test now dirties and resets output modes for
XInput, SNES, N64, SInput and all three Wii profiles through `DEFAULT_ALL`.
It requires each expected output code and mode after reset; the corrected
source passes under ASan/UBSan. These are synthetic board defaults, so the
owner's physical input map remains a separate check.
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

The pinned official HHL app was subsequently run against the production
virtual mapper instead of the fixture stub. Its expanded browser workflow
passed 27 checks, including the app's `DEFAULT_SWITCH` and
`DEFAULT_GAMECUBE` commands and fresh reads of the affected output modes.
The generated enum layout is an array of name/value entries; correcting the
test's lookup also made its previously conditional left-trigger calibration
slot check execute and pass. The virtual controller uses synthetic input
samples and a small test default map; this is app-to-production-handler
interoperability evidence, not proof of the owner's physical map or live USB
timing. No controller firmware or settings were changed.

The same 27-check browser workflow also passes with production mapper,
RGB rules, turbo and face-sequence sources linked in one sanitizer-backed
virtual controller. This adds combined optional-feature interoperability
evidence; it does not emulate the radio, physical inputs or LED current.
Enabling the optional host-profile source alongside those four components
also passes all 27 checks, including profile copy/switch and 64 persistent
saves across the modeled record-pool wrap.
