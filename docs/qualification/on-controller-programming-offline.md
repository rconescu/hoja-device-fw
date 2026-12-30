# On-controller programming: gesture arbitration foundation

Status: E18 in progress, development build option only. This is not a complete
programming editor or deployment image. The installed `1798534805 / 0xB005`
pair is unchanged.

The existing HHL Bluetooth configuration service already opens with a
Plus+Minus press in wired and wireless modes. A three-second programming
gesture cannot simply consume that chord without removing manufacturer
configuration access. A pure, bounded chord state machine now distinguishes
short release (legacy configuration request) from a continuous three-second
hold (programming entry), and a second three-second hold (exit). It suppresses
the chord from gameplay while pending, suppresses all gameplay input while
active, and requires release before normal input resumes. HOME, Power and
other controls cancel entry. It carries no persistent state across reset and
cannot write flash. The gesture now runs before the normal input snapshot only
when `GCU_PROGRAMMING_MODE=ON` is explicitly selected for an offline build.
The normal build leaves this option off. In the development build, a short
Plus+Minus release requests the existing manufacturer BLE configuration path;
a long hold suppresses gameplay input. A complete release is required before
a second long hold can exit. HOME+Plus+Minus retains its secure function.
With the separate existing turbo flag also enabled, a development-only editor
now accepts one physical face-button edge per change, Up/Down for a bounded
turbo period and Capture for hold/toggle style. It queues a single command and
persists the complete turbo record from the settings task only. Profile zero
rejects automation; a queued command is discarded if the active profile has
changed before the settings task handles it. Saved, rejected and storage-failed
results are separately reported to a future feedback layer. The regular build
remains off.
With the separate optional face-sequence flag, an L shoulder plus face-button
hold for one second arms a bounded RAM-only recording on a nonzero profile.
Release both to start; press ordinary Switch-safe face, D-pad, L/R or digital
ZL/ZR controls, then Capture to finish. Minus cancels without writing.
The recorder accepts at most eight steps and two seconds, with each step
lasting 20–500 ms. Invalid combinations, timeout, interrupted entry, profile
zero and a profile change before the settings-task save are rejected. Only a
completed valid V3 record is passed to the existing atomic record writer;
the input core never writes flash. The sequence is assigned to the selected
face button. One sequence exists per profile, so holding R shoulder plus a
face button for one second clears that profile's sequence. The clear gesture
requires release before it can be repeated; profile zero rejects it. The Mac
editor reads and edits that same V3 record. This is an
offline gesture, not yet a user instruction, because the complete graphical
guide and physical feedback check are still absent.

The optional animation layer now shows programming readiness in cyan, macro
arming/recording in purple, turbo selection in green, and bounded event blinks
for entry, exit, save, cancel and error. The selected face button lights through
the board's physical key-to-LED mapping. It displays only while connected and
yields to manufacturer notifications, pairing/connection, idle/shutdown,
charging, low battery and RGB fault/update contexts. The output-reactive RGB
effect is suppressed while programming. This is target-build and source-level
qualification, not a visually verified physical LED result; exact turbo
enabled/disabled distinction and on-controller remapping remain. The option
must not yet be installed for user evaluation.

The host ASan/UBSan test covers entry, exit, no duplicate events, interrupted
holds, short-chord configuration, other-button cancellation, timer wrap and
release suppression. The turbo edit model and its input-to-settings-task host
integration and bounded recorder input-to-settings-task integration pass
ASan/UBSan tests, including cancellation, profile guard, clear and storage
failure;
the existing production turbo virtual store tests and three C unit/runtime
tests also pass. The RP2040 target builds with
the gesture option both
off and on. The off build links 434,028 flash bytes and 131,100 RAM bytes; the
gesture-only on build links 434,804 flash bytes and 131,112 RAM bytes. The
gesture plus turbo development build links 440,444 flash bytes and 131,348
RAM bytes. These are linker
figures, not runtime high-water marks or latency measurements. The
programming+turbo+single-face recording build links 449,644 flash bytes and
131,792 RAM bytes, BIN SHA-256
`6617a29b6f65bace9d4d44a3ab4c7d3ec3182d76beaa4cbf31b521df65eb35ee`.
The next task is bounded remapping through the manufacturer mapping record,
more complete indication semantics, a graphical guide, HHL short-chord
physical regression, full firmware tests and eventual physical qualification.
