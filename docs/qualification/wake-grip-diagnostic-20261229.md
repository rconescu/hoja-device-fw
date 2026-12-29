# Combined wake and Change Grip diagnostic, source only

The installed `1798360006 / 0xB005` pair remains unchanged. The owner observed
one successful yellow Switch 2 wake followed by a white-only failed wake on
the next sleep/start cycle. Opening Change Grip/Order also made the GCU
reclaim player 1 immediately. Those observations do not reveal the failed
startup guard or the console's HID/GAP disconnect signal.

The existing default-off `GCU_GRIP_TRACE` RAM ring now records one bounded
power-on wake stage per startup, in addition to its existing disconnect
events. It records only a stage number and a small status value: no host
address, pairing key, configuration block, or button report. The read-only
`gcu-grip-trace.py` client decodes the new event. A booting controller that
can be reached through the diagnostic build's USB WebUSB path may return the
ring after a failed start; ship mode erases it, a busy connection can overwrite
its 16 entries, and a USB mode transition may make it inaccessible. It is
supporting evidence, not a guaranteed capture.

With `GCU_GRIP_VISUAL=ON`, a failed wake admission queues one diagnostic
notification when the Bluetooth task starts: red for a power or battery gate,
purple for a missing or mismatched bond/host choice, cyan for bridge, HCI or
advertising setup. It does not queue a failure notification after advertising
is enabled. The existing yellow advertising and white reconnect cues remain
the primary indications. The manufacturer's notification group must be enabled
for the extra blink to appear; an absent blink is inconclusive. This optional
diagnostic adds no timed wait and does not change reconnect policy, write
flash data, or alter the protected release when its flags are off. It may temporarily
overlay the white cue while enabled, so it is not a normal release setting.

The stage reader distinguishes no eligible Switch mode, transient charger
status, absent Classic bond, native host mismatch, PMIC source, optional host
preference, failed battery radio release, missing/low voltage sample, failed
wake radio release, bridge/radio start, unconfirmed HCI identity, and the three
advertising commands. It cannot prove RF transmission or console reception
from an HCI success response alone. A failed battery sample can mean a bridge
failure as well as low voltage; the recorded millivolts help distinguish them.

## Offline qualification

- ASan/UBSan production startup-hook tests passed with the trace enabled and
  with it off, covering valid admission, boot/power/bond guards, low voltage,
  failed radio start, identity and advertising command stages.
- RAM ring serialization, warm-reset and corrupt-RAM tests passed. The client
  accepted the new event and continued to reject malformed pages. The visual
  timing test passed a slow startup, one-shot notification, successful yellow
  advertising, and a radio failure.
- The exact RP2040 target built with the installed wake flags plus opt-in grip
  trace/visual at `SOURCE_DATE_EPOCH=1798534800`: UF2 SHA-256
  `c14c3448cc13fb9767243c521a87b1d544e116a2b3cac0de5e5fff3fab34b9ff`.
  Application FLASH/RAM: 441,892 / 135,008 bytes. A flag-off control target
  built at the same epoch: UF2 SHA-256
  `4adf4e6e76bdf323ca793c86ff027ee18a57beda26f20faebb695f1b0e034f19`,
  440,108 / 132,944 bytes. The flag-off ELF has no grip trace symbol.
- The compiled target wake hook passed RP2040 instruction-level modeled cases
  in both images. That emulator does not model the PMIC, ESP32 radio, Switch 2,
  USB mode switch, or physical LED output; it reported unsupported peripheral
  writes while running the modeled hook. These are not physical results.

The diagnostic image is isolated in the ignored owner-local
`GCU-R4K-Local/GCU-R4K-Wake-Grip-Diagnostic-1798534800` directory. It is not
an integrated release or installation authorization. A later physical session
requires a separate, reviewed closed-case installation decision. One session
should capture a successful yellow wake, an immediately subsequent white-only
start if reproducible, Change Grip/Order, console sleep and a transient RF
loss under the same image. Keep the grip shutdown candidate **off** until the
actual menu signal is identified, and verify firmware return plus all nine
settings blocks after any diagnostic deployment.
