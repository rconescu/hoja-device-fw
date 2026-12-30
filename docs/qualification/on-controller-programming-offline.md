# On-controller programming: offline qualification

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
results are separately reported to the low-priority RGB feedback layer. The regular build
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
editor reads and edits that same V3 record. The
[graphical guide](on-controller-programming-guide.md) describes the source
behavior; physical feedback and owner usability remain unverified.

The optional animation layer now shows programming readiness in cyan, macro
arming/recording in purple, turbo selection in green, and bounded event blinks
for entry, exit, save, cancel and error. The selected face button lights through
the board's physical key-to-LED mapping. It displays only while connected and
yields to manufacturer notifications, pairing/connection, idle/shutdown,
charging, low battery and RGB fault/update contexts. The output-reactive RGB
effect is suppressed while programming. This is target-build and source-level
qualification, not a visually verified physical LED result. The option must
not yet be installed for user evaluation.

The host ASan/UBSan test covers entry, exit, no duplicate events, interrupted
holds, short-chord configuration, other-button cancellation, timer wrap and
release suppression. The turbo edit model and its input-to-settings-task host
integration and bounded recorder input-to-settings-task integration pass
ASan/UBSan tests, including cancellation, profile guard, clear and storage
failure;
the existing production turbo virtual store tests and three C unit/runtime
tests also pass. The regular RP2040 target build links 434,036 flash bytes
and 131,100 RAM bytes. These are linker figures, not runtime high-water marks
or latency measurements. The
programming+turbo+single-face recording and remap build links 450,924 flash
bytes and 131,804 RAM bytes, BIN SHA-256
`cded98e2fdcedaed1c66955a10bc5274e003aac4b9bfd47b8cb7a3a48e76ab21`.
The bounded remap gesture now selects a physical source with Capture+source
held one second, then a target within three seconds. The settings task edits
one active-profile record atomically and restores the live mapping on failed
storage. Source/target are limited to the physical face, D-pad and L/R
controls, and the board's actual default Switch mapping supplies the target
output. The original manufacturer input block remains the source of truth.
The production profile handler passes a stateful virtual-flash test for
durability across restart, no-op wear, reserved controls, torn writes and
other-mode preservation. The input gesture, conflict rejection, timeout and
profile-change tests pass ASan/UBSan. See the
[graphical guide](on-controller-programming-guide.md). Physical HHL
short-chord, LED, gameplay and flash-interruption qualification remain.
