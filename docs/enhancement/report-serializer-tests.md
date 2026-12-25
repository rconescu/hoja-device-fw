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
Seven tests pass. The all-format policy test separately covers every declared
mode. A seventh production N64 encoder case confirms its ordinary A, Z, Start,
C-pad and neutral stick report with automation policy disabled; it does not
exercise a Wii session. Wii report serialization, broader packet fields, and
hardware latency remain open. This harness does not
imply physical gameplay qualification.
