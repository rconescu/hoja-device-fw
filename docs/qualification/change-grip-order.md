# Change Grip/Order disconnect regression (E14)

The owner reproduced the player-1 reclaim on the protected baseline on
2026-12-29 and again on installed combined diagnostic RP2040 `1798534800` /
ESP32 `0xB005`. On that diagnostic, opening Change Grip/Order produced a
purple blink, then white and immediate reconnection. Purple confirms a
peer-first HID channel closure, but the final GAP reason was not captured:
the USB cable did not expose WebUSB while wireless gameplay remained active,
and returning to USB mode erased the volatile ring. See the
[physical diagnostic record](wake-grip-diagnostic-20261229.md). The shutdown
policy stays default-off.

The separately authorized `1798534801` diagnostic reproduced purple then
white and immediate player reclaim. The owner suggested waiting for L+R
before reconnecting. Nintendo's Switch 2 guidance says Change Grip/Order
temporarily disconnects wireless controllers; L+R confirms a Joy-Con 2
holding position, while a Pro Controller uses its SYNC button to join from
that screen. The GCU could still use an explicit external-button gesture to
resume, but that must be a controller policy, not an assumed Nintendo HID
message. First compare the purple/green-cyan signals during Change Grip with
ordinary sleep and transient radio loss; if they overlap, a broad shutdown or
reconnect block would break legitimate recovery. A bounded disconnected
state with an explicit reconnect gesture remains an option after the event
has been identified and offline negative controls pass.

Nintendo guidance: [Joy-Con 2 Change Grip/Order](https://www.nintendo.com/en-gb/Support/Troubleshooting/How-to-Hold-the-Joy-Con-2-Controllers-2926033.html),
[Switch 2 Pro Controller pairing](https://en-americas-support.nintendo.com/app/answers/detail/a_id/68209/).

On installed `1798534803`, Change Grip produced purple on every entry and
immediately reclaimed a player slot; ordinary Switch sleep showed only the
normal fade in a separate no-write comparison. Source review narrowed the
meaning of purple: FLOSS calls
`floss_l2cap_on_link_down()` when an ACL link is lost and closes each live
HID channel **before** it emits the final GAP event. That path can produce the
same `local_teardown=false` channel callback as an explicit remote L2CAP
Disconnect Request. Thus purple alone cannot safely identify Change Grip or
justify power-off. The final GAP status and the channel-close origin must be
distinguished; an RF timeout must retain its automatic reconnect path.

An isolated, default-off diagnostic patch now carries the L2CAP close status
into the existing HID callback and classifies explicit remote channel closure
separately from ACL timeout. A simulated host remote Disconnect Request
reported `FLOSS_L2CAP_STATUS_REMOTE_CLOSED`, then local ACL `0x16`; a simulated
link timeout reported `0x08` on the channel and GAP. The nine FLOSS host
cases, production callback emulation and visual classification tests pass.
The physical Switch 2 menu's exact close origin remains unknown. No shutdown
policy was enabled or installed from this source result.

The optional Grip shutdown branch now requires the explicit remote L2CAP
channel-close status before arming the peer-close rule. An ACL-loss callback
that carries a timeout status cannot arm it, even if the eventual GAP reason
looks like a normal host termination. The compiled opt-in target passed 28
reconnect/shutdown cases, including this new negative control. The default-off
target passed its 19 existing cases; the FLOSS host sweep passed 9/9. The
opt-in build is source-only. These checks narrow a false shutdown risk but do
not prove that the Switch 2 Change Grip/Order menu sends the required event.

## Isolated virtual-cable-unplug candidate

The pinned FLOSS HID implementation also accepts a host-originated HID
virtual-cable-unplug control message. It deletes that radio bond, calls the
application's `on_control` hook, then closes the HID link locally. The earlier
default-off E14 candidate would see only the eventual local `0x16` teardown
and could resume paging from the separate HHL saved-pair record. A new
`GCU_GRIP_SHUTDOWN=ON` branch stops the Switch reconnection grace and requests
shutdown when the connected Switch host sends this explicit control message.
The branch is still OFF in normal and installed firmware. It does not erase
the manufacturer's pair record, and it leaves the existing suspend/resume,
other-mode and flag-off behavior intact.

A separate supported build with reconnect grace and this candidate, but no
Switch wake variant, exposed a missed-HID-callback gap: its GAP close could
request shutdown while leaving the application connected flag set. The
existing session-close/liveness helpers are now compiled for the candidate
independently of wake. The compiled no-wake target passes 24 callback cases,
including the missed HID callback; the wake-enabled combined target retains
its byte-identical image and 27 passing cases. The no-wake candidate UF2
SHA-256 is
`0c3b5b81ec6ee68585b15cbcb734d88b18c28a6c00f1d4e2b25244d54341ac6f`.
This is a source correction
for the isolated candidate, not evidence of the real menu event.

The compiled-target control test now models FLOSS deleting the Classic bond
before delivering an HID virtual-cable-unplug callback. With optional
exact-bond multi-host routing and grip shutdown **off**, the controller
declines reconnect grace and requests shutdown. The legacy single-slot build
still sees HHL's saved MAC/key and attempts a page; that stale record alone
cannot establish a successful authenticated reconnect. Both the 18-case
legacy control and 18-case optional multi-host callback suites pass. The
optional flag-off target UF2 SHA-256 is
`16f070a644aba235c2ddcb92cf8c4627b686ae5ec4dfac92f0ad4a25c616f06a`.
This models bond removal; it does not identify the Switch menu's actual event.

The pinned FLOSS simulator now confirms callback order, bond deletion and
local `0x16` close for a synthetic virtual-cable-unplug message: 9/9 cases
pass both with and without the isolated HID-channel patch. Compiled RP2040
callback emulation passes 27 option-on cases in both minimal and combined
builds, and 18 option-off controls, including the new event, a stale event
and an unrelated operating mode. Two isolated option-on builds at source date
`1798360010` match at UF2 SHA-256
`b729718d4b0540e0ff62449eaea5bae40ccb8ba21140b9b300c5a496bc61549a`.
The combined source-only build links with host routing, RGB, automation and
secure BLE at UF2 SHA-256
`cba7b236615b9fecf584abe1329f1e46be9585a15d26da85610295c040e20744`
(475,036 B FLASH, 137,468 B RAM). The synthetic
command is **not evidence** that the Switch 2 Change Grip/Order menu sends
it. Physical menu, sleep and transient-loss traces are still required before
the rule can enter a release. If the host actually removes its bond, a later
manual startup may require legitimate re-pairing; this has not been tested.

The owner observed that the installed RP2040 `1798360006` / ESP32 `0xB005`
pair takes player 1 again after entering the Switch 2 Change Grip/Order menu.
Expected behavior is LED fade and battery shutdown, leaving another controller
free to claim that player slot. This is a physical observation; no firmware was
installed during this investigation.

The current Switch HID disconnect callback discards its HCI reason and enters
the bounded saved-host reconnect grace. A later GAP disconnect can arrive after
that grace has already armed its first page. These paths explain how an
intentional host disconnect *could* trigger the observed re-page, but the
menu's actual HID control and HCI disconnect reason have not been captured.
In particular, a remote-user termination (`0x13`) is a candidate, not a
verified console signal.

The installed firmware does not expose its HID/GAP disconnect reason through
the normal USB configuration interface. The existing closed-shell SRAM-only
diagnostics replace the running application while active, so they cannot
observe the original application's live Switch gameplay disconnect callback.
A passive Mac Bluetooth scan can observe advertising but cannot read the
reason on a Classic link between the GCU and console. Capturing the decisive
event therefore requires a separately authorized instrumented firmware
session or suitable external Bluetooth link analysis; neither is part of the
current non-writing work. No LED observation alone identifies the HCI reason.

Further source review of `bluetooth_hal_floss.c` found the two precise probe
sites: `_bt_hal_on_disconnected(reason)` and the later
`FLOSS_GAP_EVT_DISCONNECTED` branch, which carries `evt->status` and the ACL
handle. The former currently discards the reason when the opt-in grip flag is
off. A volatile ring alone would lose evidence when the observed controller
shuts down and battery power is removed. A future diagnostic must either
retain the event until USB can read it without powering down, or persist a
small bounded trace outside the pairing/calibration regions, with an explicit
wear and privacy review. Keeping the controller powered for tracing can change
the shutdown under study, so compare the link events before any altered power
action. Simultaneous wired Mac configuration and wireless Switch gameplay has
not been demonstrated and cannot be assumed as the capture route. At the time
of that review no logging image existed; the optional trace below is later
source work, not a physical capture or qualification of the shutdown rule.

## FLOSS disconnect-path check

The pinned FLOSS simulator now drives a paired HID session through the real
HID and GAP callback paths. Remote ACL disconnects with `0x13`, `0x15` and
connection timeout reach both callbacks with their original reason and ACL
handle. In a separate scenario the peer closes only the HID interrupt channel.
FLOSS waits for the other channel, then tears down the ACL locally; both
callbacks receive `FLOSS_HCI_ERR_LOCAL_HOST_TERMINATED` (`0x16`). The Classic
bond remains intact in all four cases. All eight GCU host-sweep simulator
cases pass, including four existing connection and buffer tests.

This exposed a gap in the first shutdown candidate: it handled a direct
remote ACL `0x13` or `0x15`, but missed the modeled channel-only close whose
eventual reason is `0x16`. The later isolated candidate described below
records a peer-first HID channel close for the current ACL handle and stops
reconnect only if that same link then reports local `0x16`. An unconditional
`0x16` shutdown would risk breaking ordinary reconnection. Neither path has
been observed on the Switch 2 Change Grip/Order menu. A physical trace must
distinguish direct ACL termination, HID-channel closure, HID control messages
and console sleep before any shutdown rule is installed.

An opt-in `GCU_GRIP_SHUTDOWN=ON` source candidate cancels grace on remote-user
termination (`0x13`) or remote-power-off (`0x15`), both in the HID callback and
when GAP reports the reason later. It also recognizes a peer-first HID channel
close on the active Switch ACL followed by local termination (`0x16`), even if
only the later GAP callback runs. Local teardown, a different ACL handle and
supervision timeout retain the existing bounded reconnect policy. The option defaults to
**OFF** and is not included in the installed firmware or a deployment package.
Do not enable it in a release until a physical event capture identifies the
menu signal and confirms that normal console sleep, transient RF loss and
startup still behave correctly. If Change Grip/Order uses the same signal as a
transient loss, use a distinct observed protocol event or an owner control;
do not silently turn every disconnect into shutdown.

## Offline qualification

- The RP2040 opt-in target built as source-only version `1798360007` at
  `.git/qualification/grip-shutdown-candidate`; UF2 SHA-256:
  `e232b7de5a1b5d7389fc93a177c6dd532e443c1eedd3c6b3975b09e837b35f17`.
- The same source with the option off built at
  `.git/qualification/grip-shutdown-flag-off`; UF2 SHA-256:
  `41f146c5ff4ac44386a8eca17ab4118540755ed15c8b7a15a6965b4a16bae9a1`.
- `rp2040-switch-reconnect.mjs` executed the linked target callbacks through
  RP2040 instruction emulation: 19 opt-in cases and 17 option-off cases
  passed. Cases cover explicit remote termination, remote power-off, a late
  GAP reason after grace starts, transient link loss, HID suspend/resume,
  battery reserve, stale telemetry, manual shutdown and invalid bonds. The
  emulator stubs radio, charger and physical power hardware. Its GAP event
  fixture uses the target's short-enum layout, verified against disassembly.
- `git diff --check` passed in both source repositories.

## Combined option regression

The original callback fixture expected the single saved Switch host. The
combined multi-host build instead requires a confirmed last host and exact
bond before reconnect. The callback fixture now supplies that established
precondition and models only its paired result; the separate host-record tests
remain responsible for bond matching. It also models `memset` because this
isolated callback run does not execute the boot code that initializes the
RP2040's wrapped libc function table. An initial combined-test failure came
from these missing fixture prerequisites, not evidence of a target failure.

At `SOURCE_DATE_EPOCH=1798412810`, two uninstalled combinations compiled:

| Wake variant | GCU 1 UF2 SHA-256 | Target use | Callback cases |
| --- | --- | --- | --- |
| Battery power-on wake | `2505153ca5acf9e645e5d5e64f6f644b8445d6849ad7465479c77857c1ee4193` | 473,100 B flash, 137,448 B RAM | 19 passed |
| Powered HOME standby | `5a0f2768e45dab7fcc7cbb812ac11e64bd14de21e4b69b6ca98ea7eab6b548e0` | 476,492 B flash, 137,460 B RAM | 19 passed |
| Battery power-on wake, grip flag off | `32037fd5a4e2f6cc58438e407bed5d95e6a980061af4ff4651aca2e4a5924a73` | control build | 17 passed |

Both combine the opt-in grip policy with host selection/profile, RGB,
automation and authenticated configuration flags and the three pinned FLOSS
patches. The two wake variants are intentionally mutually exclusive in the
board build; neither combination is a release candidate. The 19-case legacy
opt-in and 17-case flag-off callbacks also still pass with the updated
fixture. These checks model the Bluetooth stack and power peripherals and
cannot establish the menu's actual event or physical shutdown behavior.

## Required physical evidence before release

1. Capture the GCU-side HID control event, HID channel closures, GAP reason
   and timing when the
   owner opens Change Grip/Order. Capture the same fields for console sleep
   and a transient out-of-range event. Use a separately reviewed diagnostic
   installation or external link analyzer after its recovery plan is approved;
   the existing SRAM-only helpers cannot run alongside the installed gameplay
   application. Do not install the shutdown candidate just to infer the event
   from LEDs.
2. If the menu uses direct `0x13`/`0x15` or the captured channel-first `0x16`
   sequence, review and separately authorize one
   candidate installation. Repeat Change Grip/Order with another controller
   ready. Confirm no re-page, LED fade and battery shutdown, and that the
   other controller can claim the freed player slot. Then confirm a deliberate
   GCU A + Power startup reconnects when the console is awake.
3. Recheck Switch 2 wake, automatic gameplay return, ordinary sleep shutdown,
   transient link recovery, battery indication, HHL configuration and power
   consumption. Preserve private settings and the installed recovery pair.

Status: **source candidate only; physical signal and acceptance unresolved**.

## Optional RAM diagnostic, source only

### Optional one-blink power LED code

The separate `GCU_GRIP_VISUAL=ON` option uses the existing RAM trace and
requires reconnect grace, a wake variant and `GCU_GRIP_SHUTDOWN=OFF`. It is
OFF in ordinary builds. During Switch gameplay, a HID control, HID channel
close or HID/GAP disconnect can set a diagnostic power LED notification after
a 750 ms settle window. The visual classifier selects the strongest observed
event in that window: green for virtual-cable-unplug, purple for a peer-first
HID channel close, red for remote-user ACL close (`0x13`), orange for remote
power-off (`0x15`), blue for timeout (`0x08`), cyan for local ACL close
(`0x16`), and pink for other reasons. This is one blink, distinct from the
ordinary yellow wake and white pairing pulses. A later event after eight
seconds can begin another diagnostic blink.

The diagnostic does not hold or cancel battery shutdown, write flash,
change the reconnect policy or keep a radio link alive. If the controller
shuts down within 750 ms, no blink is guaranteed; RAM contents are still
lost in ship mode. The color reports a priority classification, not the full
event order or ACL handle. A future owner-authorized trial should record a
video of Change Grip/Order, ordinary console sleep and a temporary link loss
under the same diagnostic image. The result must be checked against the
optional candidate before any Change Grip/Order fix is enabled. No diagnostic
image has been installed.
The notification group must be enabled in the manufacturer's RGB settings;
otherwise an absent blink is inconclusive.
An exact source-only rehearsal at `SOURCE_DATE_EPOCH=1798508688` combined
the installed `1798360006` wake options (`GCU_RECONNECT_GRACE=ON`,
`GCU_NS2_USB_ENROLL=ON`, `GCU_POWERON_WAKE=ON`,
`GCU_WAKE_WINDOW_MS=5000`, `GCU_WAKE_EARLY_RGB=ON`) with
`GCU_GRIP_TRACE=ON`, `GCU_GRIP_VISUAL=ON`, and
`GCU_GRIP_SHUTDOWN=OFF`. The target linked at 441,540 B FLASH and
135,008 B RAM; its UF2 SHA-256 is
`5b70fd3ff00d9312f642b022b0c26404fc3a97510d9b3e58055ca145c6c105fb`.
The trace/visual ASan/UBSan host test passed, as did 18 linked RP2040
reconnect callback cases under instruction emulation. This is an isolated,
uninstalled diagnostic image in the owner's local package
`GCU-R4K-Local/GCU-R4K-Grip-Diagnostic-1798508688`. The local package
contains the UF2, ELF, map, build log and SHA-256 manifest; it does not
replace the protected installed firmware. The emulated callbacks do not
model live Switch radio behavior. A blink is only a classification hint and
cannot by itself authorize the shutdown policy; a missing blink is
inconclusive if the board ships before 750 ms or RGB notification is disabled.
ASan/UBSan covers the visual timing and priority classifier; ThreadSanitizer
covers concurrent trace writers and a visual reader. The opt-in RP2040 target
build at `SOURCE_DATE_EPOCH=1798360012` passes with UF2 SHA-256
`eb3c6f284216e8e91123610af27f29916b63cc593961e64ab63e21097cdff1e3`
(440,332 B FLASH, 135,120 B RAM). A flag-off control at the earlier pinned
epoch remains byte-identical to the record-schema baseline, UF2 SHA-256
`ab774b568f7093aada06376202d775617b59f1842189950483a4ba67df5d7e7a`.
These are offline checks and do not prove physical LED behavior.

A separate `GCU_GRIP_TRACE=ON` diagnostic build records up to 16 timestamped
boot, HID control, HID/GAP disconnect, connection-failure, shutdown and grace
events in RP2040 NOLOAD RAM. Each event has one status byte and one 16-bit ACL
handle or channel status. It records no addresses, pairing keys, settings,
input reports or flash writes. The option defaults to OFF and requires the
existing reconnect-grace path while forbidding the experimental grip shutdown
policy, plus a Switch wake variant so HID suspend is captured. WebUSB command
`B8 <page>` reads three 64-byte pages; the
[`gcu-grip-trace.py`](../../scripts/gcu-grip-trace.py) client retries if their
sequence counters differ. It is a read-only RAM request, not a firmware
installation command. `cb_hoja_init` initializes the ring after system setup;
the Pico SDK maps `.uninitialized_data*` into RAM with `NOLOAD`.

The C ring test passed under ASan/UBSan for wrapping, pages, simulated warm
reset and invalid RAM. Three client tests cover packet decoding, generation
retry, malformed replies and read-only command bytes. The linked RP2040
callback emulator passed 17 opt-in and 17 flag-off cases, checking that HID
control/disconnect and GAP reason/handle reach the optional trace hook. It
models timer, power and radio peripherals; it does not execute a complete
dual-core firmware boot. Two concurrent trace writers and a reader completed a 20,000-event
ThreadSanitizer run without a race; the test models the Pico critical section
with a host mutex and does not emulate actual RP2040 spinlock hardware.
An integrated opt-in RP2040 build with battery power-on wake succeeded twice with matching UF2
SHA-256 `d906cf7275d38fb29045646be6a1ac2a56d7cc3cae65b1e84eff6ceb29da1fbe`
at `SOURCE_DATE_EPOCH=1798360007`. This is a build of source code, not an
installed release. The flag-off control build passed at UF2 SHA-256
`3ed9cfb1fe21270dbacc885d0e80143c9f5af75705ddc5293acd3ba1feac6bd8`;
its map contains no trace code, while the opt-in map places the ring in
`.uninitialized_data.gcu_grip_trace`. No controller was flashed.

The ring survives only an RP2040 software reset while RAM stays powered. Ship
mode or loss of battery power erases it. USB attach may change the active mode,
and simultaneous Mac USB access with Switch wireless gameplay has not been
verified. Therefore this tool may not capture the menu event in the real
shutdown sequence. Its use would require a separate installation review and
owner authorization, followed by a capture of the menu, ordinary sleep and
transient loss. If the trace is erased before USB access, use a suitable
external Bluetooth analyzer or a separately reviewed persistent trace design.
The current opt-in shutdown rule remains OFF pending that evidence.
Delaying `hoja_shutdown()` alone would not make the current trace readable:
the core and USB transport are deinitialized before `battery_set_ship_mode()`.
A new live-capture mode would change the shutdown under study, and writing a
diagnostic flash record would add a persistent write to the protected top-area
record pool. Neither is part of the current diagnostic candidate.

The record-pool capacity makes a naive flash trace particularly unsafe.
`hoja_use_bootloader` reserves a 64 KiB top area; the last four 4 KiB sectors
are legacy settings/Mii and radio storage, leaving twelve sectors for the
copy-on-write record pool. The GCU schema reserves IDs 0–10 across optional-feature builds,
and `record_hal.c` requires more pool sectors than IDs so a save always has an
unused sector. Allocating ID 11 in a fully enabled diagnostic build would
remove that spare and fail the build's capacity assertion. Reusing an existing
ID could overwrite settings or pairing data. The trace will therefore remain
RAM-only; no flash record ID or storage layout has been changed.

The wireless transport is also selected exclusively in `transport_init()`;
`transport_usb_init()` and its WebUSB task run only for USB transport. Merely
connecting a Mac cable during Switch Bluetooth gameplay is not a proven live
readout path. A separately reviewed external link analyzer or a capacity-safe,
owner-authorized diagnostic design is required if RAM is lost at ship mode.

### HID channel-close discriminator

The first trace build omitted the HID channel-close event that can precede a
local `0x16` ACL disconnect. A separate pinned-source FLOSS patch now adds an
optional callback when an owned HID control or interrupt channel closes.
Only the opt-in trace build applies it in an isolated source copy; the pinned
FLOSS checkout and ordinary firmware build remain unchanged. Trace event 9
records the ACL handle and two detail bits: bit 0 is control (otherwise
interrupt), and bit 1 means FLOSS had already begun local teardown. Neither
bit proves which side sent the L2CAP disconnect request, but an interrupt
close with local-teardown bit clear before a `0x16` ACL reason identifies the
previously missing channel-first path.

The pinned FLOSS simulator passes eight host-sweep cases with this callback,
including a peer interrupt-channel close before the local `0x16` ACL result.
The C trace ring passes ASan/UBSan and the read-only client passes four packet
tests. Seventeen linked RP2040 reconnect callback cases pass with the shutdown
candidate still off. The full target build links the callback and retained trace ring. This
is still source-only evidence; no controller firmware was installed and the
actual Change Grip/Order signal remains unknown.

Two isolated target builds at `SOURCE_DATE_EPOCH=1798360007` produced the
same UF2 SHA-256
`9c195ecb24176e5fb7b190d2439de169702d5c3580125da01ff028392d3f354f`.
The exact FLOSS patch SHA-256 is
`2b5ae89dc08472a26b5e464be0a8dd7a9087413dc5a408f66b9ac8db527b8cdc`.
These images were built under `/tmp` for qualification, not packaged or
installed as a release.

### Isolated channel-first shutdown candidate

The opt-in shutdown policy now remembers only a peer-first HID channel close
for the active Switch ACL handle. On the HID or fallback GAP disconnect it
stops reconnect for that marked handle only when the final reason is local
termination `0x16`; it clears the marker on a new connection, disconnect or
firmware initialization. The existing direct `0x13`/`0x15` rule remains.
The callback's `local_teardown == false` means FLOSS had not started its own
HID teardown. It does not, by itself, prove that the console initiated the
closure. The actual menu trace and ordinary-session controls are mandatory
before enabling this rule on the controller.
The patch is applied to an isolated FLOSS source copy whenever the diagnostic
or shutdown option is enabled. Both options remain disabled by default and
cannot be enabled together. The installed controller is unchanged.

The linked RP2040 callback emulator passes 24 opt-in cases, including
channel-first HID/GAP paths, local channel close, stale handle, ACL timeout,
sleep, low battery and manual shutdown. The flag-off control passes 17 cases.
Two opt-in target builds at `SOURCE_DATE_EPOCH=1798360007` match at UF2
SHA-256 `1ea1992187f903ee62a81ef914c150b1bee7b62668248a7faee8bd72fb032e9a`.
The flag-off control built at UF2 SHA-256
`0d3cf45ae4b544cc78f025a784e4a3ddf9d9ea23a84882a0c557273eaaee987e`.
The previously qualified trace variant still builds at UF2 SHA-256
`9c195ecb24176e5fb7b190d2439de169702d5c3580125da01ff028392d3f354f`
and passes 17 linked flag-off callback cases. A combined opt-in build with
host routing, RGB, automation, secure BLE and the pinned FLOSS durability/MTU
patches uses 474,556 bytes of application flash and 137,464 bytes of RAM;
its 24 linked callback cases pass. Its UF2 SHA-256 is
`a171d8ecec4c4124a40cc23f89391a12663e7c6012c7457dd02264d07a5234e1`.
These modeled callbacks and build checks cannot identify the actual menu
event or prove the shutdown behavior on hardware. Leave the candidate off
until the separately authorized diagnostic or external link capture records
menu, ordinary sleep and transient-loss sequences.

### Installed diagnostic checkpoint

After separate owner authorization, the combined wake/Grip diagnostic RP2040
`1798534800` was installed app-only with ESP32 `0xB005` unchanged. The
`GCU_GRIP_SHUTDOWN` candidate remains OFF. Normal USB, protected flash and
all nine settings blocks verified. The read-only RAM trace client was fixed
to filter interleaved WebUSB input reports; its first live read returned the
expected USB boot events. The real Change Grip/Order event remains uncaptured.
See [the diagnostic receipt](wake-grip-diagnostic-20261229.md).
