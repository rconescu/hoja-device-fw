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
There is no on-controller editor, RGB indication or persistence yet, so this
build option must not be installed for user evaluation.

The host ASan/UBSan test covers entry, exit, no duplicate events, interrupted
holds, short-chord configuration, other-button cancellation, timer wrap and
release suppression. The production RP2040 target builds with the option both
off and on. The off build links 434,028 flash bytes and 131,100 RAM bytes; the
on build links 434,804 flash bytes and 131,112 RAM bytes. These are linker
figures, not runtime high-water marks or latency measurements. The next task
is bounded editing and transactional saves through the existing profile,
turbo and macro records, followed by Mac readback, HHL short-chord regression,
full firmware tests and eventual physical qualification.
