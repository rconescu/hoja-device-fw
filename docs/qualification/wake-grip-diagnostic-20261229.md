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
advertising setup, and pink for an ineligible startup mode on `1798534801`
and later. It does not queue a failure notification after advertising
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

The first coordinated physical session reproduced both defects on the installed
diagnostic. From sleep, startup showed one brief blue Power LED blink followed
by white, with no yellow advertisement cue and no console wake. When the
console was already awake, gameplay connected in about five seconds. Opening
Change Grip/Order produced one purple blink, followed by white and immediate
reconnection. Purple identifies a peer-first HID channel closure; it does not
identify the later GAP reason. The owner reported these observations; they
have not been promoted to an automated hardware measurement.

Plugging the still-running wireless controller into the Mac did not expose
`GCU 1` WebUSB. The current transport initializes USB only for USB mode, so
the Mac could not read the wireless RAM ring. An external Power-button cycle
while USB remained attached immediately lit the Power LED again; unplugging
made it go dark. The owner then reconnected while holding A. The Mac read
`1798534800 / 0xB005` and a two-event RAM ring: USB boot followed by
`mode ineligible`, which is expected on cable power. The prior wireless
events were erased by that restart. This trace cannot establish which wake
guard failed or the Change Grip GAP reason. It would be incorrect to label
the blue blink a specific wake failure from these data.

Source review found one possible white-only path: the saved wired and wireless
defaults in the private pre-install snapshot are both Auto. Boot mode is
resolved from a one-time input capture. If A is not captured, battery Auto
starts as N64 before transitioning to Bluetooth, and the power-on wake hook
has already run while the mode is ineligible. The owner held A through startup
in earlier failures, so this is a testable hypothesis, not a diagnosis.
Battery, PMIC, host-record, bridge and advertising gates remain alternatives.

The installed image remains a diagnostic, not an integrated release or wake
fix. The grip shutdown candidate remains **off** until the menu's final GAP
reason and negative controls are identified. Any revised diagnostic image
requires separate installation authorization.

## Source-only diagnostic refinement

The optional visual classifier now reserves pink for a boot mode that was
ineligible for wake. It also correlates a peer-first HID channel close with a
later local `0x16` GAP close on the **same ACL handle**, within eight seconds.
That combination yields a distinct green-cyan cue. If purple was already
displayed before GAP arrived, the combination queues a second cue after two
seconds so the first one-shot notification can finish. A
different handle does not qualify. These cues are diagnostic only: they do
not change wake admission, radio commands, reconnect policy or shutdown.
They do not prove what the physical Switch sends until the revised image is
separately authorized and tested against sleep and transient-loss controls.

Focused ASan/UBSan trace and visual tests pass, including same-handle,
late-GAP, different-handle, and delayed mode-cue cases. The concurrent
writer/reader stress test passes. An RP2040 target build at source epoch
`1798534801`, with the installed diagnostic flags and Grip shutdown OFF,
linked at 442,172 B FLASH and 135,020 B RAM. Its UF2 SHA-256 is
`0193b1597d06a5d49452551fe837f63f70da9608ea378d73635b93cd9d6b4abe`;
its BIN SHA-256 is
`e1d2d4731e1829f898095ff9520bdd82a104233239a39f27def7508bda957241`.
An independent clean build with the same pinned source, dependencies, flags
and epoch produced byte-identical UF2 and BIN. The two temporary build trees
were removed after their checked images were copied into the local package.
At this stage the revised image was source-qualified, not physically accepted.

The revised image is preserved under the ignored owner-local
`GCU-R4K-Local/GCU-R4K-Wake-Grip-Diagnostic-1798534801` folder. Its checked
application-only installer is in the sibling
`GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534801` folder. Candidate and
installer `SHA256SUMS` files hash to
`cc8972f6c909b82a2edb11ce570a317d17af95562a628fff226d9b9821465d76`
and
`5b8d67b38268d64777aef9f79aee7dcec377a4836b4686556d43ab27ecbbe5e5`,
respectively. The source image is device commit
`c576d5f1fac94ce779ba347bc902a1bf31774a89` and HOJA library
`4b3a9e09e6ab1b99e030d69d0046c9f1cf5e318f`. A fresh owner-only
nine-block snapshot was read from the running `1798534800 / 0xB005` pair
into `Private Before 1798534801`. The exact packaged `probe` entered the
installed updater, read its layout, bootloader and protected private area,
then returned to normal with the original pair and all nine blocks unchanged.
All nine blocks in that fresh snapshot match the private pre-`1798534800`
snapshot byte for byte; no private bytes or hashes are published here.
Neither processor was flashed by this probe.

The owner then separately authorized one application-only installation of
`1798534801`. The exact packaged installer read the protected bootloader and
private area, wrote and read back the RP2040 application, then returned to
normal USB reporting `1798534801 / 0xB005`. The installed bootloader, private
area and all nine configuration blocks remained unchanged. ESP32 was not
flashed. Wireless acceptance remains pending.

The physical follow-up should compare at least three
consecutive sleep/start cycles under the same image, noting whether pink
appears in a white-only startup and whether yellow advertising occurs. It
should then compare Change Grip/Order with ordinary console sleep and a
temporary radio interruption, noting purple, a possible second green-cyan
cue, whether player 1 is reclaimed, and whether gameplay reconnects when it
should. These cues still do not replace full packet evidence if the outcomes
overlap. The new image is installed as a **diagnostic**, not a fix.

## Installed 1798534801 physical result

The owner confirmed awake-console gameplay connection. The first sleep/start
cycle showed yellow native-wake indication and woke the Switch 2. Two later
cycles showed one blue blink followed by white, without yellow, display wake
or automatic menu control. Entering Change Grip/Order again showed purple,
then white and immediate reconnection. The owner did not report a separate
green-cyan blink. These results reproduce the intermittent wake and player
reclaim; neither defect is fixed by `1798534801`.

The missing pink, red, purple or cyan startup cue is not proof that wake
admission succeeded. Source review found that the installed classifier can
replace an unshown startup-failure cue with a later Classic link event after
eight seconds. A source-only correction preserves the pending startup cue and
its focused sanitizer and concurrent-ring tests pass. That correction is
**not installed**. The blue blink could represent the later link timeout;
the failed wake stage and whether a native RF beacon was transmitted remain
unresolved. A checked, signed passive Mac scanner is prepared for a
non-writing beacon comparison. Its private identity reference is not a live
firmware or pairing check.

The signed Mac scanner was listening before one owner-performed A + Power
start near the sleeping Switch 2. The owner observed blue once, then white,
with no screen wake. The 180-second scan exited 3: `Native wake beacon not
observed within 180 seconds.` This agrees with a skipped or failed advertising
path, but a passive Mac scan cannot prove that no RF packet was transmitted or
identify the failing guard. This is one failed-start observation, not a
successful-start scanner control on the installed image. A previous scan on
installed `1798360006 / 0xB005` did observe the addressed wake beacon at
-54 dBm; see [that physical record](wake-repair-1798360006.md).

After the failed start, a read-only current-record check found RP2040
`1798534801`, ESP32 `0xB005`, a valid native record at sequence 12, and the
same active Classic console identity. The native record differs from an older
private reference, as already recorded during FW-01. The check returned the
controller to normal firmware; no pairing or firmware data was written. Since
the installed wake path needs the valid record and matching host, the older
reference mismatch alone does not explain this failed start.

The source-only classifier correction also permits a fresh purple cue after a
new peer-first HID close on a reused ACL handle, without repeating the cue for
the second channel close on the same link. Focused visual and concurrent ring
tests passed at this source-only stage. The actual menu GAP sequence
remains unknown. Do not enable automatic Grip shutdown from purple alone.

An RP2040 source-only target build with the installed diagnostic flags and
epoch `1798534802` linked at 442,900 B FLASH and 135,020 B RAM. Its GCU 1 UF2
SHA-256 is `e05ba3c7bffbb133f37ba55c517cd584fe37074e786e8f547af1c31842d77430`;
the BIN SHA-256 is
`16f6a0513454ea4c2f00e177056e926b30ae1165efd7d2928d684a2e224a1d60`.
This build is a source rehearsal, not an authorized installation or a wake
fix. A second clean build at the same epoch and flags produced a byte-identical
UF2. At that build checkpoint, the installed pair remained
`1798534801 / 0xB005`.

The uninstalled image and closed-case installer are preserved in the ignored
owner-local `GCU-R4K-Wake-Grip-Diagnostic-1798534802` and
`GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534802` directories. Their
`SHA256SUMS` SHA-256 values are respectively
`516c974d76f17edaa5345e237cfa7cf823f1d05ccf16a7f73c962431457d0f55`
and `3893ee89775c964409c5146b600eb96f0b735e6194f6da16b023839c53fcc47d`.
The exact package verified its source/target pair, recovery references and
application-only layout. Its non-writing updater probe entered and exited
successfully, preserving the installed `1798534801 / 0xB005` pair and all
nine settings blocks. A fresh read-only private snapshot is stored in
`GCU-R4K-Local/Private Before 1798534802` and is excluded from Git.
Installation of this revised diagnostic requires separate owner authorization.

The owner separately authorized one `1798534802` RP2040 application-only
installation. The exact packaged installer matched the fresh private snapshot,
entered the existing closed-case USB updater, wrote the application once, and
verified full application readback. The installed bootloader and private top
area remained unchanged. Normal USB then reported RP2040 `1798534802`, ESP32
`0xB005`, and all nine settings blocks unchanged. No ESP32 or pairing write
occurred. Wireless wake and Change Grip behavior on this image remain pending
owner observation; this installation does not establish either defect is fixed.

## Installed 1798534802 physical result and follow-up

The owner repeated sleep/start and Change Grip observations on installed
`1798534802 / 0xB005`. The failed wake still gave one blue blink followed by
white, with no Switch screen wake; Change Grip still gave a purple blink and
immediately reclaimed a player slot. Thus neither behavior changed. The
first cue correction did not reveal the failed startup stage.

Source review found a second ordering defect: a startup failure first shown
after a slow boot was marked as displayed while its eight-second hold window
still began at the original wake event. A subsequent Classic timeout could
replace the notification before the RGB renderer displayed a frame. A
source-only correction now starts the startup cue hold window when that cue
is handed to the renderer. A focused test models this exact late-display,
immediate-timeout order. This correction is **not installed**; the actual
failed wake guard remains unknown. The Change Grip shutdown policy stays off.

The source-only `1798534803` RP2040 target with unchanged diagnostic flags
linked at 442,924 B FLASH and 135,020 B RAM. Its UF2 SHA-256 is
`4b3aea284c20a4f4bdd3c340f4842b7b342c8fcea63053398192cfb2e125f12a`
and BIN SHA-256 is
`c460002453444a1e802d264427c33b4eec197332516dba86fa24a15032379da0`.
Focused visual tests, including the late-display timeout case, and concurrent
ring stress pass. A second clean build at the same epoch and flags produced a
byte-identical UF2. This build has not been installed or physically qualified.

The exact source-qualified image and closed-case installer are prepared in
ignored owner-local directories with suffix `1798534803`. Their `SHA256SUMS`
SHA-256 values are
`39d4c9b8f1ffdd8c78c07d0d733b3faa2b3bfd849ac0f3f666cd726553fe019d`
and `afa55145f0222c626dfa9278a0b46610fb8bb10bab1f66e5002c529ad2e4a498`.
The packager verified the source/target firmware pair and recovery references.
Installation remains separately authorized only after a fresh private backup
and the exact package's non-writing device probe. The current installed pair
is still `1798534802 / 0xB005`.

The owner reconnected the GCU to the Mac. The exact `1798534803` candidate
and installer `SHA256SUMS` files verified. The packaged snapshot tool confirmed
running `1798534802 / 0xB005` and wrote an owner-only nine-block backup to
`GCU-R4K-Local/Private Before 1798534803`. The exact packaged `probe` entered
the existing HOJA updater, read the bootloader and private area, then returned
to the original running pair with all nine settings blocks unchanged. No
application, ESP32, pairing or private-flash write occurred. Installation
still requires separate explicit owner authorization.

The owner subsequently authorized one `1798534803` RP2040 application-only
installation. The exact checked closed-case installer matched the fresh
private backup, wrote the application once, verified its full readback, and
confirmed unchanged bootloader and private top area. Normal USB reported
`1798534803 / 0xB005` with all nine settings blocks unchanged. No ESP32 or
pairing write occurred. The revised cue timing has not yet been physically
observed during a failed wake; wake and Grip behavior remain unresolved.

The owner then tested `1798534803` wirelessly. On the failed sleep/start,
the Power LED blinked blue once and then white, with no yellow or separate
pink/red/purple/cyan startup cue and no Switch screen wake. Change Grip/Order
produced purple on **every** entry, followed by white blinking and immediate
reconnection. The repeated peer-first HID close is therefore physically
observable, but purple alone does not supply the final GAP reason or prove
that a shutdown rule would be safe during unrelated link loss.

In a separate no-write comparison on the same installed pair, ordinary
Switch 2 sleep produced only the normal LED fade, with no purple blink.

The target ELF contains the strong `cb_hoja_poweron_wake`, trace-init,
trace-note and visual-task symbols; its device-init path calls the wake hook.
Source order calls `gcu_grip_trace_init` before `boot_init` and the wake hook.
Thus missing color is not explained by an absent build symbol or that basic
initialization order. It still cannot distinguish a bypassed hook, a
successfully enabled but very brief advertisement, another RGB overwrite,
or a console/radio path that failed after HCI accepted advertising. A previous
failed-start Mac scan on `1798534801` saw no addressed beacon; it does not
prove RF absence on `1798534803`. No further image is authorized.

## Source-only combined discriminator

The wake hook records `ADV_STARTED` after HCI accepts advertising enable even
if the power-source check then interrupts the advertising window. The
installed visual classifier gave neither case a follow-up cue. A source-only
diagnostic now shows a post-window green cue for completed HCI advertising
and red when that window was interrupted. Yellow still marks the original
advertising-enable event; white remains the Classic reconnect indication.
These cues distinguish software stages, not verified RF packets or console
reception.

The same source-only build also distinguishes an explicit remote L2CAP HID
channel close from an ACL link loss and shows the final GAP reason after a
matching channel close. This is necessary because FLOSS produces a peer-first
HID close on both paths. The nine-case FLOSS host model distinguished remote
L2CAP closure from timeout, compiled RP2040 callback emulation preserved the
installed reconnect policy while recording both classes, focused visual
tests and concurrent trace stress passed, and a target build linked at
443,836 B FLASH and 135,044 B RAM. The compiled flag-off target passed 19
callback scenarios, including explicit remote L2CAP close and ACL timeout.
An isolated shutdown-on target also built with the diagnostic visual flag
off and passed 27 callback scenarios. That option remains off in the
diagnostic and installed firmware; its simulated cases do not identify the
Switch 2 menu event.
The HAL callback change is preserved in personal library fork commit
`17b571f`; the pinned FLOSS patch applies to the unchanged upstream FLOSS
revision in an isolated build tree. Neither change modifies manufacturer
upstream or the installed radio image.

The `1798534804` UF2 SHA-256 is
`9ce9791a97ed9d029a32994502819582bd7c7409793df6384bcc82e1ed2fa3d3`;
BIN SHA-256 is
`c086503763a016cf85ca41ec79ccdf1e6c5e96735fa66728ae715b8aa4cdbf9c`.
An independent clean build at the same epoch and options produced identical
UF2 and BIN hashes. The attached Mac still identifies a GCU 1 in normal USB
mode; no mode switch or controller write was used for this source check.
No `1798534804` image has been installed or authorized for installation.

The exact `1798534804` image and a closed-case app-only installer are staged
in the ignored, owner-local `GCU-R4K-Local` directory. The packager pins the
UF2/BIN hashes above, the `1798534803 / 0xB005` source pair, and the unchanged
ESP32 image. The installer defaults to a non-writing probe and retains the
fresh-backup, version, protected-bootloader and private-area gates. Packaging
and recovery integrity do not constitute authorization to install or a
guarantee of recovery from a nonbooting application.

**Installer correction, 2026-12-29:** review of the exact staged launcher
found that `select_release()` knew `1798534804`, but the CLI parser's
`--release` choices omitted it. The source and owner-local copy now include
the option. The owner-local installer checksum is
`2865b10e9b870276dffcf26ffa35dc40cbd67147f2ef61ab807049f864947c14`;
its `SHA256SUMS` was regenerated and verified. The receipt now pins installer
source commit `01d5fb92` while retaining the original diagnostic image and
library revisions. The CLI regression and 11
other closed-case update tests pass. The exact packaged `probe` then verified
the attached normal GCU, entered the existing HOJA updater, read protected
bootloader and private flash, returned to the unchanged source firmware and
matched all nine settings blocks. The probe made no flash write. This does
not authorize installing `1798534804` or establish nonbooting recovery.
The owner-local image `SHA256SUMS` file hashes to
`df441374d1b8c43bc10ac6901ed45ee10aa7a144ef2ef62c43f3f888a27aaf71`;
the installer `SHA256SUMS` file hashes to
`e8cf58b43244131d064115b73bd2bf205ff32b92a27dbb9819fa39720fdc05ad`.
Its source revision receipt pins installer `01d5fb92`, image `5855f304`,
library `17b571f`, and the unchanged recovery manifest. All 12 package and
image entries, the recovery kit and 12 installer selection/readback tests pass.

The subsequent read-only ROM record check on installed `1798534803 / 0xB005`
found a valid own-identity native pairing record at sequence 12. Its saved
console address matches the active Classic Switch address and the older
private reference address; its key differs from that older reference. The
tool prints equality only, not addresses or keys, and returned to unchanged
normal firmware. The older reference is preserved. This establishes neither
why the key changed nor why wake skipped: the current wake-admission check
uses the stored console address, and the exact failed startup stage still
requires the diagnostic. No pairing record was written by this read.

Before any later diagnostic installation, the closed-case backup tool was
extended to select the exact installed `1798534803 / 0xB005` source pair.
Its six fault/atomic-save tests passed. A supervised, read-only updater
capture saved the current installed 32 KiB bootloader, full 64 KiB private
top area and all nine manufacturer blocks to the owner-only
`GCU-R4K-Local/Private Recovery Capture 1798534803 20261229` folder.
Both protected-region hashes and all nine blocks verified against the fresh
settings snapshot; the private top also matched the prior `4803` preinstall
capture. The controller returned to normal firmware. This software-entry
capture does not establish recovery from an application that cannot boot.

### Superseding visual-cue correction (source-only, 2026-12-29)

Review after packaging 1798534804 found an RGB diagnostic visibility defect:
Auto connection renders `_anm_hold_leds`, while `anm_handler_tick()` applied
one-shot notifications only to `_current_ani_leds`. A queued wake-stage cue
could therefore be hidden by Auto's white connecting frame. This is a
diagnostic defect, not proof of the failed wake's cause. The corrected
1798534805 source applies a pending one-shot cue to the frame actually sent
during Auto hold. Normal manufacturer status and all flag-off builds retain
their existing path. The 4804 image remains uninstalled and should not be
used to infer a wake stage from an absent color.

The 4805 target build linked at 444,396 B FLASH and 135,044 B RAM. The
source-built UF2 hashes to
`da95f13a75f6adba4b39bc4a8ca8e8d025f4f2023def73ffd461335b6523744f`;
the app BIN hashes to
`05bc299578a281ddb9bce6633e68f1391b6a089ac8de6aa487155690d5df84b6`.
The compiled Grip trace and stress suites and 13 closed-case installer
selection tests pass. An independent clean rebuild from committed source
reproduced both hashes, the flag-off target built, and the exact owner-local
package and recovery kit passed manifest verification. The installer decoded
the 411,628-byte reviewed application from that package. A fresh read-only
hardware preflight is still required before requesting a new, explicit 4805
installation authorization. The installed pair remains 1798534803 / 0xB005.

**Live non-writing 4805 preflight:** the Mac identified one normal `GCU 1`.
The exact packaged preflight verified nine compatible pair entries, all
2,480 recovery-kit files, hardware GCU-R4K, installed 1798534803 / 0xB005
and nine consistent settings blocks. A fresh owner-private nine-block
snapshot was saved in `GCU-R4K-Local/Private Before 1798534805`; every block
matches the earlier 4804 preflight snapshot. The exact packaged closed-case
`probe` entered the installed HOJA updater, read and verified its protected
bootloader and private top area, and returned to normal 4803 / B005 with all
nine blocks unchanged. It made no flash write. A separate, explicit 4805
authorization remains required; this software-entry probe does not prove
recovery from a nonbooting application.

**Authorized 4805 installation and postflight:** the owner explicitly
authorized one RP2040-only 1798534805 application installation. The exact
packaged updater verified its source pair, private snapshot, reviewed app,
installed loader and private top area. Every application sector and the full
application readback matched; the protected loader and private top area were
unchanged before reboot. Normal USB identified 1798534805 / 0xB005. The
packaged installer's final exact nine-block comparison stopped because block
0's last 11 bytes changed in the live read. A separate read established that
all other bytes and eight other blocks matched the preinstall snapshot. Those
11 bytes matched exactly the new `GID1` five-minute RGB idle-policy marker
that 4805 initializes in RAM when a blank older block is loaded. A
non-writing updater read **after** 4805 boot confirmed the entire private
top flash and bootloader still match the preinstall receipt hashes. The GCU
returned to normal 4805 / B005, and a second read found nine stable blocks.
This is a postflight comparison defect, not evidence of a persistent settings
write. The source installer now allows only that exact documented volatile
marker for 4805; all other bytes and versions remain strict. Its 14 tests
pass. The owner-local original installed package remains immutable for
provenance. No rollback or second firmware flash was performed. Switch 2
wake and Change Grip/Order still require coordinated physical evaluation.
