# Optional face automation through production report encoders

The host harness links the production SNES, GameCube, Slippi and XInput report
generators, plus the production Switch and SInput input adapters, with the
production optional turbo, face-sequence and mode-policy functions. It supplies
deterministic mapped input and a neutral D-pad/stick fixture; the encoders and
adapters themselves are unchanged. AddressSanitizer and UndefinedBehaviorSanitizer
run each case.

For each of the six modes, a configured sequence consumes a two-face
trigger and serializes only the requested face output while an unrelated
system button remains set. Turbo serializes the physical face as pressed in
its on phase and released in its off phase. The tests check actual report
structure fields for the four direct encoders, including SNES's active-low
button bits; Switch and SInput checks stop at their production API input
structures before the external HID libraries serialize them.

Run `python3 -m unittest discover -s tests/gcu-qualification/report-serializers -p 'test_*.py'`.
Six tests pass. The all-format policy test separately covers every declared
mode, including pass-through for Wii and N64. Full Switch Pro and SInput HID
packet serialization, Wii and N64 serialization, and hardware latency remain
open. This harness
does not imply physical gameplay qualification.
