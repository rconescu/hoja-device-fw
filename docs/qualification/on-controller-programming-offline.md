# On-controller programming: gesture arbitration foundation

Status: E18 in progress, development build option only. This is not a usable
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
There is no RGB feedback, on-controller remapping, macro recording or complete
cancel/clear interface yet, so this option must not be installed for user
evaluation.

The host ASan/UBSan test covers entry, exit, no duplicate events, interrupted
holds, short-chord configuration, other-button cancellation, timer wrap and
release suppression. The turbo edit model and its input-to-settings-task host
integration pass ASan/UBSan tests; the existing production turbo virtual store
tests and three C unit/runtime tests also pass. The RP2040 target builds with
the gesture option both
off and on. The off build links 434,028 flash bytes and 131,100 RAM bytes; the
gesture-only on build links 434,804 flash bytes and 131,112 RAM bytes. The
gesture plus turbo development build links 440,444 flash bytes and 131,348
RAM bytes. These are linker
figures, not runtime high-water marks or latency measurements. The next task
is bounded remap and macro editing through the existing profile and macro
records, RGB feedback below critical indications, a graphical guide, Mac
readback, HHL short-chord regression, full firmware tests and eventual
physical qualification.
