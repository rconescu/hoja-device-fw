# On-controller programming: gesture arbitration foundation

Status: E18 in progress, source-only. This is not an enabled programming mode
or deployment image. The installed `1798534805 / 0xB005` pair is unchanged.

The existing HHL Bluetooth configuration service already opens with a
Plus+Minus press in wired and wireless modes. A three-second programming
gesture cannot simply consume that chord without removing manufacturer
configuration access. A pure, bounded chord state machine now distinguishes
short release (legacy configuration request) from a continuous three-second
hold (programming entry), and a second three-second hold (exit). It suppresses
the chord from gameplay while pending, suppresses all gameplay input while
active, and requires release before normal input resumes. HOME, Power and
other controls cancel entry. It carries no persistent state across reset and
cannot write flash. The engine is not yet called by the firmware; neither
legacy BLE configuration nor gameplay behavior changes in this increment.

The host ASan/UBSan test covers entry, exit, no duplicate events, interrupted
holds, short-chord configuration, other-button cancellation, timer wrap and
release suppression. The next implementation task is to wire this arbitration
into the input/legacy-config paths behind an off-by-default build option,
then add bounded editing and transactional saves through the existing profile,
turbo and macro records. The Mac readback and full firmware regression must
pass before any image is prepared for physical evaluation.
