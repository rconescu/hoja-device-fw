# Native trigger calibration, source qualification

The Mac and iPhone configuration views now expose the existing HHL hover
calibration command for the GCU V1's two trigger inputs. The app adds no
firmware command or settings format. The official HHL app remains available.

The owner must export a fresh private, device-bound `.hjb2` active-settings
backup first. The transaction reads all nine manufacturer blocks twice and
requires exact equality with that backup. It sends hover `START_ALL`
`[04, 01, 7F, FF]` and waits for `[04, 01, 7F, 01]`. The owner then presses
each trigger to the membrane without clicking its digital stage, releases
it 3–4 times and selects Finish. The app
sends hover `STOP` `[04, 01, 00, FF]` and requires `[04, 01, 00, 01]`.
It reads the 256-byte hover block twice and checks both copies match. Only
the calibration flag, GCU trigger slots 11 and 13, and the manufacturer's
mechanical-detection bits may differ from the original. An analog trigger
must show more than 128 ADC counts of travel; explicit or detected mechanical
triggers are exempt. Unknown layout versions and other changes are rejected.
The repeatable
[`test-trigger-calibration-layout.sh`](../../tests/gcu-qualification/test-trigger-calibration-layout.sh)
passed against the pinned production C structs: `hoverConfig_s`
is 256 bytes, slots start at byte 2, trigger hardware version is byte 146,
and the left/right hardware bytes are 147/148. This matches the native
decoder's offsets; it does not replace target or physical validation.

After these checks, the app sends the ordinary `SAVE_ALL` command, requires
its success reply, and reads all nine blocks twice. The final bytes must
match the backup except for the verified hover block. Timeouts, invalid
replies, disconnected Bluetooth or unexpected settings changes stop the
transaction without an automatic retry. START and STOP edit live RAM before
SAVE_ALL. If interrupted, power cycle before gameplay and compare all
settings with the exported private backup before another write. The 120-second
sampling deadline bounds an abandoned session. Re-export a new backup after
successful calibration.

Four focused transaction tests cover the full sequence, stale backup,
malformed replies and layout, insufficient travel, unrelated byte changes,
unstable reads, and explicit mechanical triggers. The full 120-test Core
suite passed with one optional owner-kit skip and the two Apple tests passed.
Mac and iPhone app release bundles compile the client orchestration. These
tests do not simulate CoreBluetooth callback timing or real ADC sampling.
The HHL virtual-controller suite previously exercised the production hover
command and modeled input extremes. Physical trigger feel, saved persistence
after a power cycle, app transport, and coexistence with a live HHL session
remain unverified. No controller firmware or settings were changed.
