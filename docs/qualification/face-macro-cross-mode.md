# Face-only macro reuse across compatible modes

The optional B5 V3 single-face macro now plays in GameCube, Slippi, SNES,
XInput and Steam Input as well as Switch Pro **only when every recorded step
contains face output A/B/X/Y**. The existing production face-mode policy
already verifies that those six modes share mapped face slots 0–3; Wii and
N64 remain excluded. A V3 record with D-pad, shoulder or digital-trigger
output remains Switch-only. V4 button triggers and V2 extended chords retain
their prior Switch-only behavior. HOME, Power, Plus, Minus, Capture, analog
travel and recovery gestures cannot be synthesized.

The format and saved record are unchanged. The ordinary mapper applies the
same output after profile mapping and the existing connection/automation
gate; it cancels on another input, disconnect or profile change. The Mac
editor shows the expanded behavior only if the static device block advertises
`GFM1`. Earlier firmware therefore retains its older Switch-only guidance.
This does not claim arbitrary all-mode macros or per-mode sequences.

Offline qualification on 2026-12-30:

- Production validator/runtime/host-failure C tests: 3/3 under ASan/UBSan,
  including V3 face-only playback in the non-Switch path and rejection of a
  V3 D-pad output in that path. The production policy test checked every
  supported and excluded report format.
- Focused Mac capability/render tests passed. `GFM1` appears once in the
  full-option RP2040 BIN; installed 4805 does not advertise it.
- Two separate full-option RP2040 source builds matched: BIN SHA-256
  `236d543062c708126a88a73d391c29599921c9969241ea3b5e7d87f2b9686e89`,
  UF2 SHA-256
  `e119c82021a85eb3845fb02ffa27c110a23cbbca62fa36e6f50c8bf15db4ccab`.
  Linker usage: 496,316 / 978,944 B application FLASH and
  139,748 / 262,144 B primary RAM. The closed-case recovery symbol gate
  passed. This is a source rehearsal, not an installation package.

Live input cancellation, report output and RGB feedback in each mode still
require physical acceptance on a separately reviewed release. No firmware or
settings were written to the controller for this increment.
