# GCU-05 intermittent installed wake: read-only investigation

**Historical investigation of the `1798120004` failure.** The owner later
installed the minimal `1798360005` correction through the closed-case updater;
its wireless result is pending. See [the installation receipt](closed-case-hotfix.md).
The owner reported one
battery-powered A + Power startup on RP2040 `1798120004` / ESP32 `0xB005`
that showed a white reconnect pulse but did not visibly send the usual
yellow/orange startup indication or wake the Switch 2. A subsequent controlled
console test reproduced the failed wake. The GCU's true off state immediately
before the original morning attempt and its exact button-hold timing were not recorded.

## Evidence and limits

- The installed source is device commit `55d43ba`, library `1993ebf`, with a
  five-second addressed BLE wake window and early RGB. Its startup hook first
  requires an explicit Bluetooth Switch-mode choice, battery-only power,
  Classic pairing and a stored native bond. It then checks PMIC power, boots
  ESP32 `0xB005`, samples battery voltage against a 20% reserve and tries the
  native advertisement. Every failure returns to ordinary Classic startup.
- The hook sets a **white** pulse before the addressed radio exchange. White
  light is therefore not evidence that the native transmission was skipped;
  nor does it prove transmission succeeded. The radio result is not exposed
  by the installed application after boot.
- The installed boot path captures face inputs once in `hover_init` before
  resolving the mode. If A is released before that capture, the later default
  Switch mode can reconnect over Classic while `mode_chosen` remains false and
  the native wake hook skips its announcement. The owner confirmed using
  A + Power, but the hold timing at that capture is unknown.
- A fresh, read-only normal-USB snapshot confirmed `1798120004 / 0xB005` and
  found all nine public configuration blocks unchanged from the previous
  private snapshot. The owner-only reference native bond matches the current
  GCU identity and Classic host address. Native record ID 6 and the private
  Classic link key are outside these nine WebUSB blocks; the native record
  was subsequently read from RP2040 ROM, as recorded below.
- Record ID 6 uses the power-safe top-flash pool. Source inspection found no
  direct evidence that a manufacturer settings save erases its newest whole
  copy. A later ROM read confirmed the current whole record. A software
  BOOTSEL reboot alone does not verify application-independent ROM entry.

Plausible remaining causes include an A press released before the boot-mode
sample, an intermittent PMIC/battery/radio startup failure, an announcement
missed by the console during the five-second window, or changed console-side
enrollment. None is established by LED color or the USB snapshot.

## Prepared passive capture

[`gcu-wake-startup-scan.py`](../../scripts/gcu-wake-startup-scan.py) validates
the owner-only bond file, current snapshot, installed firmware pair, signed
Mac scanner and matching identity/Classic host before starting a single
180-second CoreBluetooth scan. It prints no address or pairing key and sends
no controller command. The longer window allows time for the owner to respond
to the cue and does not change the controller's five-second wake transmission.
The signed scanner now accepts a private bond **file
path**, avoiding a host address in the process command line. Six synthetic
privacy/integrity cases passed; the current private files passed its plan-only
check; both new and legacy scanner argument validation passed. One physical
scan was attempted and is recorded below.

When the owner is available, first start the GCU in A + Power mode while the
Switch 2 is awake and verify menu control. Put the Switch to sleep, wait at
least one minute, and confirm a face-button tap is inert. With the GCU then
off and the Switch screen dark, run the local command below. After it prints
`scanning`, hold A alone for one second, add Power for four seconds, release
Power but keep A held until the GCU first lights up, then release A and note
screen wake, LED sequence and time to menu control.
Do not press Power a second time during the 40-second capture. The GCU must
be unplugged from USB for this battery-powered test.

```sh
cd ~/git/gc-ultimate-v1
python3 scripts/gcu-wake-startup-scan.py \
  --snapshot GCU-R4K-Local/GCU-05-Regression-Snapshot-20261226 \
  --bond 'GCU-R4K-Local/Wake Goal Bench/Private/own-ns2-bond.bin' \
  --app 'GCU-R4K-Local/GCU-05-Wake-Scan-v2/GC Ultimate BLE Check.app' --scan
```

The private snapshot should be refreshed from normal USB if configuration or
pairing changes before the test. macOS may ask for Bluetooth access to the new
signed app. A beacon observed by the Mac with a dark Switch screen shows that
the GCU transmitted the expected addressed payload, but does not establish
console reception. A beacon plus screen wake but no gameplay isolates the
Classic handoff. No Mac beacon is inconclusive because CoreBluetooth can miss
a five-second burst; one controlled repeat or a read-only native-record ROM
check would then discriminate further. Screen wake with no Mac detection is a
successful console wake with a missed Mac observation. Any trial in which the
GCU was still on before the A + Power press is invalid for startup wake.

The installed firmware, power thresholds, configuration and pairing were not
modified. Do not deploy the separate powered-standby or GCU-06 builds to
investigate this installed-path regression. GCU-05 physical acceptance remains
blocked pending correction and repeated wake/reconnection qualification.

## Controlled physical follow-up

The owner confirmed gameplay on an awake Switch 2, put the console to sleep,
waited 60 seconds, and found a face button inert with the screen dark. During
the next A + Power startup, the Mac's original 40-second passive scan did not observe
the addressed native wake advertisement. The Switch screen stayed dark and
the GCU blinked white. Turning on the console with its own Power button then
allowed the same GCU session to reconnect and control the menu. Reconnected
to the Mac, it still reported `1798120004 / 0xB005`, and all nine readable
configuration blocks matched the earlier private snapshot.

A read-only, same-port RP2040 ROM check found a valid native record ID 6 at
sequence 12. Its native host identity matches the active Classic host identity.
The complete native record differs from an older owner-only enrollment
reference; because both device and host identities match, the difference is
in the stored key. The installed power-on wake path discards that key and
constructs its advertisement from the device and host identities, so this
reference mismatch does not explain the failed broadcast. The ROM reader
rebooted the application and verified the installed firmware pair after each
read; it did not write flash or leave a private flash dump on disk.

The owner added that the GCU had timed out the prior night with a blue power
LED, then was manually powered off. The installed Power shutdown macro holds
for three seconds, deinitializes, and asks the charger to enter ship mode;
this path does not update the native pairing record. A later trial retained A
through the controller's boot illumination to protect its mode sample. The Mac
scan remains supporting evidence only: its absence does not prove
the radio never advertised. The console wake failure is physically observed;
the skipped guard, radio failure, five-second timing, and console reception
remain unresolved alternatives.

The owner subsequently observed one A + Power startup with a yellow power LED
that woke the Switch 2, followed by a second A + Power startup after putting
the console to sleep and waiting about a minute for a dark GCU Power LED. The
second showed no yellow blink and did not wake the console. The owner recalls
that the first unusual failure began after the Switch slept from inactivity,
leaving the GCU with a blue Power LED; the GCU was then manually powered off.
This confirms intermittent console wake on the installed pair, but the Power
LED alone cannot identify which startup guard or radio step ran.

The original Mac scan allowed only 40 seconds from app launch, so an
asynchronous cue could outlast its window. The rebuilt private scanner listens
for 180 seconds. For a second controlled trial, the Switch screen and GCU Power
LED were dark, a face button was inert, and the owner held A from before Power
until the GCU lit. The GCU blinked white and did not wake the Switch; the Mac
scanner found no matching beacon during the full 180-second listening window.
This weakens the missed A-mode sample explanation. Neither scan can by itself
prove that no beacon was transmitted. A paired comparison after a read-only
USB/ROM reset followed.

The installed shutdown path asks the charger to enter ship mode but ignores
the result; if the charger command fails, the firmware sleeps five seconds and
reboots, leaving shutdown unconfirmed. This source-level failure path could
matter to the reported blue Power LED,
but it was not observed directly. The startup hook also relies on a single
initial battery status snapshot: a transient PMIC status read failure would
skip native wake and still allow subsequent Classic reconnection. These are
investigation targets, not established causes.

After the second failed capture, turning on the console did not restore GCU
gameplay within the owner's observation period. The Mac briefly saw no matching
USB device, then detected the GCU after the owner reconnected the cable; no HHL
site was needed. Read-only USB again found `1798120004 / 0xB005` and no change
to any of the nine blocks. A same-port, read-only ROM check found the native
record still valid, returned the controller to normal firmware and verified
both versions. After this read-only USB/ROM reset, the owner put the Switch to
sleep, unplugged the GCU, waited for a dark Power LED and inert face button,
then held A through the boot illumination. The Mac observed the expected
wake-shaped beacon at -51 dBm. The Switch screen woke, the GCU Power LED
blinked yellow, and menu control returned automatically. No flash or settings
write was made. On the immediately following console sleep, the owner again
confirmed a dark GCU Power LED and inert face button, then used the same A-held
startup. This time the GCU blinked white, the Switch stayed asleep, and the
Mac found no matching beacon in 180 seconds. Turning on the Switch afterward
did not restore menu control while the GCU kept blinking white; the screen
returned to sleep after about ten seconds. Thus the two adjacent controlled
trials differ in wake advertisement, display wake, and gameplay handoff, with
the intervening Switch sleep/GCU shutdown as the observed state transition.
This is stronger evidence of a startup-state or radio-init reliability problem
than of a missing bond, but does not identify the exact failing guard or HCI
step. There was no persistent firmware or settings write between the trials.

## Source-only reliability hardening

The charger can initialize successfully and then return an empty status from
its single 1 ms first read. The installed hook treats that as a reason to skip
wake. The source candidate now retries the status read at most three times,
10 ms apart, only after charger initialization succeeded. External power and
low-voltage checks remain independent fail-closed gates. The production radio
bridge's 300 ms HELLO wait was shorter than the normal ESP32 version probe's
bounded startup allowance. The source candidate permits up to 1,500 ms for a
late bridge greeting; it adds time only when the bridge is late or absent.
These are plausible reliability corrections, not a proven root cause.

The actual startup hook passed ASan/UBSan host tests with early RGB enabled and
disabled, including transient/failed PMIC reads, external power, low battery,
missing bonds, and mode guards. The production wake radio passed ASan/UBSan
tests for a 900 ms delayed bridge greeting, a 1,600 ms timeout, LE advertising,
identity mismatch, and power interruption. The compiled RP2040 wake hook also
passed linked instruction-level simulation with modeled boot, PMIC, pairing,
and radio calls. Two separate integrated builds of the power-on configuration
(`RECONNECT_GRACE=ON`, `NS2_USB_ENROLL=ON`, `POWERON_WAKE=ON`, five-second wake,
early RGB) produced the same UF2 SHA-256
`8f4b3dec9834803d7e48f50fcfb5342bed7ea30f7b360858584d5adeff22501a`.
The ELF uses 439,720 bytes text and 118,700 bytes BSS. The build and emulator
do not model a real PMIC, ESP32 startup, RF, Switch reception, or Classic
handoff. The broader current-branch image is packaged owner-locally but has
not been flashed; the installed pair remains `1798120004 / 0xB005`.

## Installed-source minimal candidate

The installed build is based on device `55d43ba` and library `1993ebf`.
Unlike the current development branch, it compiles the wake exchange from
`recovery/ram-standby/radio_probe.c`. That file still had a 300 ms bridge HELLO
deadline in both the battery sample and wake exchange. The current-branch
timing change in `wake_radio.c` did not change the installed source path.
The exact installed-source delta is preserved in
`patches/installed/55d43ba-wake-startup-reliability.patch`: retry a transient
initial battery snapshot only after PMIC initialization, and allow 1,500 ms
for each of those two bridge greetings. The patch includes direct tests for
the new battery retry and fail-closed cases. It changes no ESP32 source,
pairing records, charger thresholds, configuration format, or controller mode.

An isolated owner-local worktree uses those exact installed revisions and the
patch. Its target build with the installed flags and
`SOURCE_DATE_EPOCH=1798360005` succeeded twice from distinct build trees,
yielding identical UF2 SHA-256
`d05dbd061eea7fcfa8e5f77dcaeca3f10632780e7209f4f199e691ff3792acf0`.
The actual startup hook passed ASan/UBSan host checks with early RGB on and
off, including missing PMIC, external power, three failed reads, successful
transient retry, mode guards, and low-voltage protection. This image is **not
installed or physically validated**. A doubly late or absent bridge could add
up to 2.4 seconds compared with the installed startup, so physical timing
measurement remains mandatory. The first failed test after a successful wake
must also be repeated; one successful startup is insufficient.

The white-only failure affects both native wake and Classic gameplay
reconnection: manually waking the console while the GCU continued to blink
white did not restore control, and the console slept again after about ten
seconds. This favors a shared startup or radio fault over a console-only wake
reception problem, but it does not prove which guard or exchange failed.

The isolated owner-local image is at
`GCU-R4K-Local/GCU-R4K-Installed-Hotfix-1798360005/` and its offline installer
at `GCU-R4K-Local/GCU-R4K-Enhancement-Installed-Hotfix-1798360005/`.
The original installer verified its 33 files and exact image/recovery hashes. In a clean
minimal environment, its plan-only path selected the installed pair as source
and the hotfix pair as target, required an RP2040 write and no ESP32 write, and
requested no controller operation. The reverse recovery plan mapped back to
the protected installed RP2040 image. The power/charger/reconnect regression
suite passed all seven scenarios. The package and patch are prepared for
review, but **no persistent write has been performed for this candidate**;
GCU-05 remains blocked on a controlled physical acceptance run.

The owner authorized a single `1798360005` installation but asked that the
case stay closed, so the physical-button preflight was canceled and no flash
write occurred. A [sealed-case HOJA update path](closed-case-hotfix.md) is now
physically verified for read-only entry and exit, with application-only
installation and interrupted-write resume qualified in simulation. This
supersedes the hardware-button preflight requirement for this owner's
controlled experiment; it does not prove rescue from every possible valid
but nonbooting application.
