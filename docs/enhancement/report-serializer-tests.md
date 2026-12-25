# Optional face automation through production report encoders

The host harness links the production SNES, GameCube and XInput report
generators with the production optional turbo, face-sequence and mode-policy
functions. It supplies deterministic mapped input and a neutral D-pad/stick
fixture; the report encoders themselves are unchanged. AddressSanitizer and
UndefinedBehaviorSanitizer run each case.

For each of these three modes, a configured sequence consumes a two-face
trigger and serializes only the requested face output while an unrelated
system button remains set. Turbo serializes the physical face as pressed in
its on phase and released in its off phase. The tests check the actual report
structure fields, including SNES's active-low button bits.

Run `python3 -m unittest discover -s tests/gcu-qualification/report-serializers -p 'test_*.py'`.
Three tests pass. The all-format policy test separately covers every declared
mode, including pass-through for Wii and N64. Full Switch Pro, Slippi, SInput,
Wii and N64 serialization and hardware latency remain open. This harness
does not imply physical gameplay qualification.
