# Face-only macro reuse across compatible modes

The optional B5 V3 single-face recording and V4 face-button macro now play in
GameCube, Slippi, SNES, XInput and Steam Input as well as Switch Pro **only
when every step contains face output A/B/X/Y or a release**. The existing
production face-mode policy
already verifies that those six modes share mapped face slots 0–3; Wii and
N64 remain excluded. A V3 or V4 record with D-pad, shoulder or digital-trigger
output remains Switch-only. V4 D-pad/shoulder triggers and V2 extended chords
retain their prior Switch-only behavior. HOME, Power, Plus, Minus, Capture, analog
travel and recovery gestures cannot be synthesized.

The format and saved record are unchanged. The ordinary mapper applies the
same output after profile mapping and the existing connection/automation
gate; it cancels on another input, disconnect or profile change. The Mac
editor shows the expanded behavior only if the static device block advertises
`GFM1`. Earlier firmware therefore retains its older Switch-only guidance.
This does not claim arbitrary all-mode macros or per-mode sequences.

Offline qualification on 2026-12-30:

- Production validator/runtime/host-failure C tests: 3/3 under ASan/UBSan,
  including V3/V4 face-only playback in the non-Switch path and rejection of
  non-face outputs and triggers there. The production policy test checked
  V3 and V4 in every supported and excluded report format. The output RGB
  transition suite verified V4 face output after report admission.
- Focused Mac capability/render tests passed. `GFM1` appears once in the
  full-option RP2040 BIN; installed 4805 does not advertise it.
- Two separate full-option RP2040 source builds matched: BIN SHA-256
  `5e2b647536209ffe045ce30348e0abe5202813c8233a38cfb058ded97782efa2`,
  UF2 SHA-256
  `2dbccb17b26104e603fa869a15b6acd9178951dd92a986f7ae1d3eea0378275e`.
  Linker usage: 496,284 / 978,944 B application FLASH and
  139,748 / 262,144 B primary RAM. The closed-case recovery symbol gate
  passed. This is a source rehearsal, not an installation package.

Live input cancellation, report output and RGB feedback in each mode still
require physical acceptance on a separately reviewed release. No firmware or
settings were written to the controller for this increment.
