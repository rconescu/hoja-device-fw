# Combined wake and Change Grip diagnostic

The original diagnostic source review preserved the installed
`1798360006 / 0xB005` pair. The owner observed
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
  `de64396309d7128d81a064587e28f68a280cbc7d62d79d7ddfd1a0cf5feeacfb`.
  Application FLASH/RAM: 441,892 / 135,008 bytes. A flag-off control target
  built at the same epoch: UF2 SHA-256
  `3b23e78e1f4fee9c33f38157691905d78bdb06a83e17d80b6c263ebdd1d434cb`,
  440,116 / 132,944 bytes. Both builds use HOJA library
  `4b3a9e09e6ab1b99e030d69d0046c9f1cf5e318f`, which corrects bounded
  ship-mode short-write retries. The flag-off ELF has no grip trace symbol.
  A second clean, isolated build at the same epoch produced a byte-identical
  diagnostic UF2.
- The compiled target wake hook passed RP2040 instruction-level modeled cases
  in both images. That emulator does not model the PMIC, ESP32 radio, Switch 2,
  USB mode switch, or physical LED output; it reported unsupported peripheral
  writes while running the modeled hook. These are not physical results.
- The exact diagnostic UF2 and BIN match byte for byte in the validated app
  range. The diagnostic UF2 embeds bootloader SHA-256
  `8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a`,
  different from the physically installed bootloader
  `ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48`.
  A future update must therefore use the app-only route and preserve the
  installed loader. The exact captured installed loader accepted this
  diagnostic BIN in instruction emulation and reached its reset vector.
  The emulator did not execute that new application from reset, so physical
  boot success and closed-case recoverability remain deployment risks.
  The tested application-only extraction is 409,124 bytes. This structural
  check and the loader emulator do not authorize installation.

The diagnostic image is isolated in the ignored owner-local
`GCU-R4K-Local/GCU-R4K-Wake-Grip-Diagnostic-1798534800` directory. The separate
`GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534800` folder now contains a
reviewed, hash-pinned closed-case **application-only** installer. Its exact
manifest verified five pair references, 2,480 recovery files, the diagnostic
UF2/BIN and the different embedded bootloader hash. A fresh private nine-block
backup was captured with the packaged code, and the attached controller read
back as `1798360006 / 0xB005`. The exact package's `probe` entered the existing
HOJA USB updater, checked the installed bootloader, protected private area and
target application binding, then returned to normal `GCU 1` with the original
pair and all nine blocks unchanged. It made no controller flash write. The
package `SHA256SUMS` digest is
`74be8f6bcb05f071150f79a0d5e1dd2d38971d21c2321e4ab1a8ca0d2d29b366`;
the candidate manifest digest is
`35c3476ba72702551b49fed133ea2198fb14c5b51df39e09aee933e616706a36`.
The installed bootloader-to-new-app handoff remains an instruction-level
result, not a physical boot qualification.

After separate owner authorization, the exact closed-case installer wrote only
the diagnostic RP2040 application. Every written sector and complete
application readback matched. The installed bootloader and private area were
unchanged; normal USB then identified `1798534800 / 0xB005` and all nine
configuration blocks matched the fresh private snapshot. ESP32 firmware was
not written. The separate owner-local baseline rescue bundle preserves the
checked `1798360006` application-only image and all three `0xB005` radio
images; its `SHA256SUMS` digest is
`a652029bd272883f47165bdeba8459c1b52d5e69e99849c8ee3b5bd0d1e8ecbb`.
The exact private 64 KiB was double-read against the preserved capture before
the diagnostic write. Historical hardware-button entry into RP2040 BOOTSEL
and ESP32 ROM is independent of application firmware, but a restore of this
exact pair after a completed nonbooting diagnostic has not been physically
performed and may require opening the shell.

The first live read-only `B8` trace attempt encountered an interleaved WebUSB
input report (`0xFF`) before the requested page. The Python client now filters
input and stale pages with a bounded read; seven client tests and one live
three-page read pass. The first live trace recorded diagnostic boot and a
`mode ineligible` wake stage because USB startup was used. This is expected
on the Mac and says nothing about the battery-powered Switch wake defect.
No firmware update was needed for this client correction.

The diagnostic is installed, but it is not an integrated release or a wake
fix. The coordinated physical session must capture a successful yellow wake,
an immediately subsequent white-only start if reproducible, Change Grip/Order,
console sleep and a transient RF loss under the same image. Keep the grip
shutdown candidate **off** until the menu signal is identified.
