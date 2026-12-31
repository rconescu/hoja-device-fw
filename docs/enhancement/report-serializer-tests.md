# Optional face automation through production report encoders

The host harness links the production SNES, GameCube, Slippi and XInput report
generators, the production Switch and SInput input adapters, and their pinned
NS-LIB-HID and SINPUT-LIB-HID packet encoders with the production optional
turbo, face-sequence and mode-policy functions. It supplies deterministic
mapped input and a neutral D-pad/stick fixture; the firmware and vendor
encoders are unchanged. AddressSanitizer and UndefinedBehaviorSanitizer run
each case. The Switch test suppresses three existing vendor-only compiler
warning classes; the sanitizer checks remain active.

For each of the six modes, a configured sequence consumes a two-face
trigger and serializes only the requested face output while an unrelated
system button remains set. Turbo serializes the physical face as pressed in
its on phase and released in its off phase. The tests check actual report
structure fields for the four direct encoders, including SNES's active-low
button bits. Switch and SInput also check the final 64-byte HID report IDs
and face/system button bytes produced by their vendor libraries. The test
fixtures make no claim about physical transport timing or console acceptance.

Run `python3 -m unittest discover -s tests/gcu-qualification/report-serializers -p 'test_*.py'`.
Eight tests pass. The all-format policy test separately covers every declared
mode. The production N64 encoder case confirms its ordinary A, Z, Start,
C-pad and neutral stick report with automation policy disabled. A new Wii
case calls the production input adapter with the production aim, IR and
gesture helpers: remote A/HOME/up, Nunchuk C and a stick value remain ordinary
inputs, then release to neutral. It drives the production NWII protocol encoder
through its default `0x30` remote-button report and checks pressed and released
bytes. It then selects `0x32` and waits through the production extension attach
delay, checking Nunchuk C/stick and Classic A/HOME/L packet fields. A simulated
short Power tap selects Classic through the production mode handler. The harness
also selects `0x31`, `0x33`–`0x37` and `0x3D`, checks each encoded report ID and
length and confirms remote A survives every layout that contains remote buttons.
The interleaved `0x3E`/`0x3F` pair alternates as expected. Automation remains
disabled for the Wii format. A live Bluetooth session, physical IR pointer
aiming and hardware latency remain open. This harness
does not imply physical gameplay qualification.

The Switch case also checks every ordinary face, shoulder, system and D-pad
button as a separate production `0x30` packet, plus centered and opposing
stick extremes. This exposed a signed-to-unsigned conversion before the
Switch adapter's 12-bit clamp: an out-of-range negative mapper result wrapped
to the opposite edge. The adapter now retains the signed result through the
clamp. The test injects a damaged-input magnitude to cover that boundary;
normal mapped magnitudes retain their previous packet bytes. The focused
Switch test and all eight ASan/UBSan report-mode tests pass. Two independent
flag-off GCU-R4K target builds at `SOURCE_DATE_EPOCH=1798360008` match at UF2 SHA-256
`946c34baeb38be286232caf92fd8c92b6b213d2c72ba379ef3b8d480b00e1891`.
This is source-only qualification; the installed firmware was not changed.

A later test-only extension injects deterministic IMU samples into the actual
Wii input adapter after the short Power tap selects Sideways mode. It checks
all three transformed accelerometer axes, three MotionPlus rate axes and the
resulting `0x31` production packet accelerometer bytes, including low bits
carried in the button byte. The initial assertion landed on a queued
mode-change response rather than a data report; the fixture now waits through
the existing 50-report settle interval before checking the packet. All eight
sanitizer-backed report-mode tests pass. This does not validate physical IMU
calibration, radio transmission, Wii console acceptance or IR aiming.

The same production encoder now passes an IR report boundary check: a `0x33`
report hides all four dots until the console enables IR, then carries the two
synthetic aim dots while leaving the unused two invisible. The eight
sanitizer-backed mode tests pass. A further right-stick nudge moves the first
encoded dot toward lower X, following the production aim helper. The first
nudge test produced NaN because the older fixture initialized only the vendor
packet layer and skipped `core_wii_init`, which initializes the aim state.
The fixture now calls the production core initializer and supplies a resting
1 g IMU sample; the sanitizer run passes. This was a test setup defect, not
an observed firmware defect. Real camera geometry and on-console cursor
behavior still require separate physical qualification.

The production N64 serializer also now covers neutral stick, nominal
half-axis movement and both saturation limits through the actual stick
concat callback. It preserves ordinary button fields while the axis inputs
change. All eight sanitizer-backed report-mode tests pass. The host fixture
does not model the physical stick ADC, calibration or N64 console bus timing.

The Wii production adapter and pinned packet encoder now also pass a focused
Classic Controller regression for both analog triggers, their L/R click
threshold and active-low button bits, and two opposing stick extremes. The
same left-stick sample is found at the documented extension offset in
`0x32`, `0x34`–`0x37` and `0x3D` reports. The focused ASan/UBSan test passes;
firmware source and the installed controller were unchanged. Physical Wii
input, radio timing and accessory compatibility still require hardware.

The Wii production harness now checks the Sideways profile's initially
unattached extension, the edge-triggered attach/detach toggle, a long Power
hold that must leave Classic mode unchanged, and the next short tap wrapping
Classic back to Upright with its Nunchuk. The focused Wii case and all eight
sanitizer-backed report tests pass. The test models production input and
packet code but does not exercise the physical Power shutdown circuit or a
real Wii link.

The opt-in V5 player now feeds the same production serializers in all ten
explicit operating-mode layouts, including all three Wii layouts. Each case
checks a V5 logical button transition in its encoded report and retains a
system control; N64 also checks a V5 analog stick value through its encoder.
All eight sanitizer-backed serializer executables pass. The fixture injects
the production player's output at the mapper/serializer boundary. It does
not exercise the whole mapper, scheduler, accepted transport slot, console or
physical input timing. The integrated 4810 image keeps V5 disabled.
