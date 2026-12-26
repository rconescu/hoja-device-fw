# GCU-05 intermittent installed wake: read-only investigation

**Status: unresolved physical regression, no flash.** The owner reported one
battery-powered A + Power startup on RP2040 `1798120004` / ESP32 `0xB005`
that showed a white reconnect pulse but did not visibly send the usual
yellow/orange startup indication or wake the Switch 2. The owner cannot run a
console test at this checkpoint. The GCU's true off state immediately before
that attempt and the exact button-hold timing were not recorded.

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
  GCU identity and Classic host address. The installed native record ID 6 and
  private Classic link key are outside these nine WebUSB blocks. They were not
  re-read, so persistence of either cannot be inferred from this comparison.
- Record ID 6 uses the power-safe top-flash pool. Source inspection found no
  direct evidence that a manufacturer settings save erases its newest whole
  copy, but current record validity still needs a ROM read if the over-air
  result points to a startup skip. A software BOOTSEL reboot alone would not
  verify application-independent ROM entry.

Plausible remaining causes include an A press released before the boot-mode
sample, a controller that had not truly shut down, a missing or invalid native
record, an intermittent PMIC/battery/radio startup failure, an announcement
missed by the console during the five-second window, or changed console-side
enrollment. None is established by LED color or the USB snapshot.

## Prepared passive capture

[`gcu-wake-startup-scan.py`](../../scripts/gcu-wake-startup-scan.py) validates
the owner-only bond file, current snapshot, installed firmware pair, signed
Mac scanner and matching identity/Classic host before starting a single
40-second CoreBluetooth scan. It prints no address or pairing key and sends
no controller command. The signed scanner now accepts a private bond **file
path**, avoiding a host address in the process command line. Six synthetic
privacy/integrity cases passed; the current private files passed its plan-only
check; both new and legacy scanner argument validation passed. The actual
radio capture remains unperformed.

When the owner is available, first start the GCU in A + Power mode while the
Switch 2 is awake and verify menu control. Put the Switch to sleep, wait at
least one minute, and confirm a face-button tap is inert. With the GCU then
off and the Switch screen dark, run the local command below. After it prints
`scanning`, hold A alone for one second, add Power for four seconds, then
release both and note screen wake, LED sequence and time to menu control.
Do not press Power a second time during the 40-second capture. The GCU must
be unplugged from USB for this battery-powered test.

```sh
cd ~/git/gc-ultimate-v1
python3 scripts/gcu-wake-startup-scan.py \
  --snapshot GCU-R4K-Local/GCU-05-Regression-Snapshot-20261226 \
  --bond 'GCU-R4K-Local/Wake Goal Bench/Private/own-ns2-bond.bin' \
  --app 'GCU-R4K-Local/GCU-05-Wake-Scan/GC Ultimate BLE Check.app' --scan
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
blocked pending the capture and any follow-up it justifies.
