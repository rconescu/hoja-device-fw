# WebUSB source ownership prerequisite

## Final bulk-reply handoff check

The direct and cross-core deferred bulk-reply paths now recheck their captured
sink generation immediately before calling the captured sink. A deterministic
handoff at that boundary previously allowed the legacy USB or BLE-like send
callback to submit a reply after a different transport claimed ownership. The
compiled production WebUSB fixture now injects handoffs at both sites,
including the USB sink without a session-aware callback, and observes no
stale send. ASan/UBSan and ThreadSanitizer pass. The official HHL application
completed 21 operations against the production-handler virtual controller,
including persistence and calibration. Default and opt-in secure RP2040
targets built at source epoch `1798412810`; their UF2 SHA-256 values are
`30f09cf828e71f0cac9ec3ab4684349dd459b3eab9ffc0bfc2d66a5089d3d199`
and `6e0bfbb56f68fb726f3ab65cd56a62107b1e12657698459bc311ef9c847da50c`.
The app regions use 433,236 and 442,892 FLASH bytes respectively, with
131,228 and 131,560 RAM bytes.

The final check narrows a source-level handoff window; it cannot retract a
packet already queued by TinyUSB or the radio, or make the check and external
send one atomic operation. Live transport coexistence still needs physical
qualification. These builds remain ignored local evidence, not release or
installation images. The installed controller was unchanged.

## Live input sink handoff

The follow-up now gives the BLE configuration and dongle input sinks an
optional session-aware final callback. The WebUSB stream prefers that callback
while retaining the original USB callback. BLE captures its connection handle,
rechecks the session after the queue-capacity decision and passes the captured
handle to the notification call. Dongle rechecks the session and link before
bulk send. Production BLE, dongle and generic WebUSB fixtures reject same-sink
reclaims; the BLE fixture also forces a reclaim during its capacity check.
WebUSB passes ASan/UBSan and ThreadSanitizer; BLE and dongle production
fixtures pass ASan/UBSan. The pinned official HHL app passes 21
browser-to-virtual-controller operations. Protected and optional secure
RP2040 target builds at source epoch `1798412810` pass with UF2 SHA-256
`6a1d26f077d2bc4c20d2583f2592f3dc2f3a5332804adb4753108a729232bba5`
and `c48c44dee24519b0ad59a50d3f32e9441eeb9bb8fb3adcc95590171d4eddd503`.
The latter uses 449,404 application flash and 133,400 RAM bytes. This closes
the tested stale-generation send path; it cannot retract a packet already
accepted by the radio queue. Live radio and Apple/HHL coexistence still need
physical qualification. No firmware was installed.

Follow-up fault injection found that input readiness could remain cached
across a transport reclaim while the eight-millisecond report interval had
not elapsed. It could also survive `webusb_stream_stop()` followed by a new
command on the same connection. Both negative controls failed on the prior
source. The cache now records its sink session and a stream epoch; either
change requires a fresh readiness check. A stream stop after report
construction also suppresses the pending input. Production WebUSB tests pass
under ASan/UBSan and ThreadSanitizer, and the unchanged official HHL app
passes 21 browser-to-virtual-controller operations. Protected and optional
secure target builds at source epoch `1798412810` pass with UF2 SHA-256
`815ec20ec0189b32c3116373e95f14f66c5de7f225477fd90fdc58b0ac8b8194`
and `f61e8ded051929a5f5cd4714931cd458fd4fc70ec1a97ea7b864a4c2e8f798f4`.
The latter uses 449,308 application flash and 133,400 RAM bytes. This is
source-level qualification only; no firmware was installed. A handoff after
the final check inside a transport send still requires transport-specific
qualification.

The production live input path previously checked the global sink's
`send_input` pointer and later dereferenced the global sink again after
constructing a 64-byte report. An authenticated settings-only sink has no
`send_input` callback. A transport handoff at that point could call a null
pointer; a handoff to another streaming sink could send the old input report
to the new owner. The source test failed before the fix.

The input path now captures one sink session after draining replies, uses its
ready callback, rechecks that session before sending, and sends through the
captured sink. A forced handoff during readiness and two forced handoffs
immediately before send (to a settings-only sink and to a new input sink)
produce no stale report. The compiled production WebUSB fixture passes
ASan/UBSan and ThreadSanitizer. The pinned official HHL application passes
21 browser-to-production-virtual-controller operations with RGB, turbo,
face-sequence and profile extensions compiled. Protected power-on wake and optional secure
BLE target builds pass at source epoch `1798412810`, with UF2 SHA-256 values
`56c819acd4384072267027e5187438c3bc112757b6f73ceae25efc1e71095de2`
and `ccaf0371c06e0e64b5f59ce120385b4eb42f84351fdb751575ac6e4e0c732120`.
The latter uses 449,020 application flash bytes and 133,388 RAM bytes.
This closes the observed global-pointer handoff gap. A transport could still
change after the final session check inside the old sink's send call; live
radio queue behavior and physical HHL/Apple coexistence remain unqualified.
No image was installed.

This source change does not alter the installed GCU firmware. It binds queued
configuration commands to the transport that owns the global WebUSB reply
sink. USB calls the existing `webusb_command_handler` entry point, which now
dispatches only while the USB sink is active. Legacy BLE and dongle task
queues capture a sink session when receiving a command and present it at
dispatch; a reconnect through the same sink invalidates the old command.
When another sink is current at dispatch, an out-of-date queue item or USB
packet is refused before it can change settings, update the live input view or
send a reply through that sink. The manufacturer wire format and command
handlers are unchanged.

`tests/gcu-qualification/test-webusb.sh` compiled the production WebUSB and
settings handlers under ASan/UBSan. It verified normal USB reads/writes,
malformed packet handling, a BLE-like owner accepting its own commands, and
USB and stale-owner read/write attempts being refused without mutating a
configuration block or sending a reply. The GCU 1 default-off build passed at
`SOURCE_DATE_EPOCH=1798412810`: UF2 SHA-256
`bb86f61dfde580e258202f35af0158bc392d00ac93e9b7dc228a8d900fa699ac`,
BIN SHA-256
`f2282364cb80dd1191e6abecc4311351275af16caf787f3c775e17544864218c`.
The experimental secure-service build with all three pinned FLOSS patches
also passed: UF2 SHA-256
`540aeefc3e34544f748aad9f16d2195d19adce0306061471a80dee4ec5b5fdae`,
BIN SHA-256
`f05d2bd763bf9b8235c800106799e5569bbc5429ef1ba411e4cb6ab865a14a54`.
Both builds are ignored local qualification artifacts, not installer images.

This check covers **command admission**, not exclusive ownership of the sink
for an entire asynchronous operation. `webusb_set_sink` is still unconditional;
an in-flight confirmation callback could run after another transport takes
over. Secure settings writes therefore remain disabled. Before enabling them,
add atomic or single-task sink claim/release, bind each asynchronous reply to
its originating session, cap the response queue, validate an explicit write
allowlist, and inject disconnect, competing-transport and power-loss failures.
The official HHL application has not been physically retested against this
source revision.

## Guarded transport release

The BLE configuration disconnect and dongle stop paths now call
`webusb_set_sink_if_current` with their own static sink. A delayed disconnect
cannot reset a different transport's active sink or release its game-input
hold. The compiled production WebUSB fixture exercises a stale BLE-like
release after another sink has taken over, the successful current-owner
release, and a repeated stale release. ASan/UBSan passes. Default and
experimental secure-mode target builds pass at the pinned timestamp; their
UF2 SHA-256 values are respectively
`0b159712a180b8ab676e130ab2ad6b9617a861ad820f678e96d27d2249d3ea7a`
and `32fa40f092be1bf038bfd098bb3eeeef37083a0954a68cf7d56fc23e9877fc4f`.
These ignored artifacts are not installed or approved for deployment.

This guard covers stale release in the transport task, where sink changes
originate. It does not establish cross-core exclusive ownership, prevent a
previously saved sink from becoming obsolete while BLE owns the sink, or bind
deferred confirmations to a session. Secure writes remain disabled pending
those changes and fault-injection coverage. Physical HHL compatibility also
remains untested for this revision.

## Reconnect-bound RGB replies

WebUSB now assigns a generation to each sink claim, including a reconnect by
the same sink pointer. The RGB rule queue captures that session when accepting
an operation. Its task drops an operation queued before a disconnect and sends
its reply only to the originating session; a same-transport reconnect cannot
receive the old reply. Deferred WebUSB output also carries the generation and
is discarded when that generation is no longer current. The source uses
atomic loads for the sink pointer and owner core; the deferred ring itself is
not yet a fully synchronized cross-core queue.

The compiled production WebUSB fixture passed ASan/UBSan with same-pointer
reconnect and stale-reply refusal. The production RGB rule handler passed a
host test with a queued read and a queued write invalidated by a same-sink
reconnect, plus the existing record, fault and stress cases under ASan/UBSan.
The default-off RP2040 target and an opt-in secure-service plus RGB target
built successfully at `SOURCE_DATE_EPOCH=1798412810`; their UF2 SHA-256 values
are `10fbe47754946aaaaa7b43147ff82cdf6aa53aa81ecca0b71254b6ea500d8627`
and `2c7a57c10afdcddf7a2c293d3c5bb4bd79ff462881fb6e527f219a887b16bbec`.
These are ignored, uninstalled qualification images.

The official HHL Gamepad Config checkout at `811c6e0` also passed all 21
browser-to-virtual-controller checks with the production WebUSB, settings and
optional RGB/turbo/sequence/profile handlers compiled. This exercises the
manufacturer application and virtual USB/flash behavior, not a physical BLE
handoff.

Other queued vendor handlers and manufacturer confirmation callbacks still
use pointer-only or current-sink replies. A sink can also change after the
RGB task's last prewrite check. Exclusive session ownership through the
whole write and a safe cross-core deferred queue remain prerequisites before
enabling sensitive wireless configuration writes. The legacy unencrypted
token path is not suitable for those writes.

## Reconnect-bound automation settings

The optional turbo and face-sequence setting queues now use the same session
ticket. A command queued before a transport reconnect is dropped without a
flash write or reply to the new session. Each task rechecks its session before
saving; the immediate read and error replies also use the captured ticket.
Their production handlers passed six ASan/UBSan host test targets, including
same-sink reconnect write suppression and existing failed-flash, profile and
input behavior. The combined secure-service/RGB/turbo/sequence target built
with UF2 SHA-256
`ff92bff5f66e9bc2ab8edcc7ca07a5144f8fae955f9a9cca455f847cfb69d9dd`.
The pinned official HHL app passed 21 checks again against the rebuilt
production-handler virtual controller. The combined image remains ignored
and uninstalled; these checks do not establish wireless security or physical
compatibility.

## Reconnect-bound host control

The optional `0xB2` host selection and preference queue also captures a
session ticket. It drops a command queued before a same-transport reconnect,
rechecks before persistent save, and refuses to send a delayed confirmation
to the new link. Its production handler passed the 20,000-request concurrency
fixture and host-record tests under ASan/UBSan, including a stale queued
clear-confirm command that made no record change or reply. The combined
secure/RGB/automation/host-control RP2040 target built at the pinned timestamp
with UF2 SHA-256
`a91261e14e586d854d14c7419df245790f34672e103f06d0a3f13a02e3a6df51`.
The official HHL app again passed 21 browser/virtual-controller checks.
This is uninstalled source qualification; live host switching and wireless
authorization remain unverified.

## Reconnect-bound private profile restore

The opt-in inactive-profile restore transaction (`0xB7`) now binds BEGIN,
all data parts, COMMIT, task write and acknowledgement to one WebUSB session
generation. A same-USB-sink reconnect after a queued COMMIT causes no record
write and sends no old acknowledgement; the owner can begin a fresh
transaction. All seven production-handler virtual-flash restore cases pass,
including torn writes, timeout, changed target and same-sink reconnect.
The final default-off and combined opt-in RP2040 target builds passed at the
pinned timestamp, with UF2 SHA-256 values
`5da2643eb1f115d6c99b20ad1979ac6728677873aa36cf5e956ab4af6ddca94b`
and `defe605280ac10f01d533b161308390637f41d1fb92654977d9611dcfc124fe2`.
The pinned official HHL app passed 21 browser/virtual checks after this
change. The physical controller and its private profiles were untouched.

The standard manufacturer SAVE_ALL acknowledgement now also uses the session
captured when the save was accepted. A same-USB-sink reconnect suppresses
the old acknowledgement, and a later new save still succeeds. Five
production-handler virtual manufacturer-restore tests and the compiled
WebUSB sanitizer fixture pass. This binds the acknowledgement; it does not
cancel a save already underway when the connection drops.

The profile task still cannot hold an exclusive session claim across an
in-progress flash operation. Other manufacturer confirmations and profile
reads have not yet been migrated to session tickets; do not enable sensitive
wireless writes on the strength of this transaction alone.

## Bounded cross-core deferred queue

The deferred WebUSB ring now protects its head, tail and packet copies with a
bounded atomic lock while local interrupts are disabled. A sink change either
clears the ring under that lock or leaves old entries tagged with their
previous session for the next drain to discard. The transport `send` callback
runs after the queue lock is released, so a slow dongle or USB send cannot
block the producer inside the critical section. The ready flag is atomic.

The compiled production WebUSB fixture checked a cross-core deferred reply,
discard after sink re-claim, and 2,000 concurrent producer/consumer replies.
It passed ASan/UBSan and ThreadSanitizer. The default-off and combined opt-in
target builds passed at `SOURCE_DATE_EPOCH=1798412810`, with UF2 SHA-256
`07f7ac3879951a4cb6e5c69f90eeba01ccf7b86e1efedeef7eade9bed8ea0378`
and `a6cfcc18d694f41953578d18062676b26e9797117d023e8d285410eca4520572`.
The combined app uses 454,764 of 978,944 application flash bytes and 135,112
of 262,144 RAM bytes. The official HHL app passed 21 virtual-controller
checks after the queue change. These images are ignored, uninstalled test
outputs.

The bounded lock may drop a reply if another core holds it beyond 128
attempts; session-aware callers receive failure, while legacy void callers
can only observe a timeout. An ownership change
can still occur after the last session check but during an already-started
transport send. The BLE predecessor sink can also become obsolete while a
BLE session is active. These cases need a transport-level ownership policy
and physical interoperability tests before secure wireless writes are
enabled. Earlier sections record the state at their respective checkpoints;
this section supersedes their description of the deferred ring.

## BLE predecessor invalidation

A BLE configuration session can temporarily take the dongle's WebUSB sink.
Previously, if the dongle stopped during that session, the BLE disconnect
restored the stopped dongle as reply owner. The dongle stop path now tells BLE
to discard that predecessor before it releases its own sink. The production
BLE callback fixture passed ASan/UBSan for three transitions: restoring a
still-running predecessor, falling back to USB after dongle stop, and leaving
a newer owner intact after a late BLE close. Default-off and combined opt-in
RP2040 target builds passed at the pinned timestamp, with UF2 SHA-256
`7ca9e135b2d31803e8cf2d7e02151c26ec8b6a78790f56509f9bf031e7e2d4a5`
and `e17f7542b5d267f194a4187e6d78e416902acbcbd6128747b4c73ef224c64680`.
Both are ignored, uninstalled qualification images.

This fixes the known stopped-dongle predecessor. It does not serialize a
transport send with a concurrent ownership change, nor establish an
encrypted, authenticated settings-write channel. The official HHL app's BLE
workflow and the physical dongle/BLE overlap remain to be tested on hardware.

## Queued command session admission

The legacy BLE and dongle receive queues now retain the WebUSB generation
captured at packet arrival. Production dispatch refuses a queued packet when
its link has ended, even if the same sink pointer belongs to a new link.
The dongle's queued app-unread marker follows the same rule; an old marker
cannot stop the new session's input stream. Receive callbacks also refuse
packets when a competing transport owns replies. The immediate USB handler
retains its original entry point and wire format.

The compiled production WebUSB handler passed ASan/UBSan and ThreadSanitizer,
including a same-sink stale command refused before a configuration write.
The compiled production BLE callback fixture passed ASan/UBSan for old and
current queued packets. A separate ASan/UBSan host fixture extracts the
production dongle receive, unread and task-dispatch functions and passed
same-sink reconnect, pending-reply delay, valid command, stale unread and
competing-sink cases. Default-off and combined opt-in RP2040 target builds
passed at `SOURCE_DATE_EPOCH=1798412810`; their UF2 SHA-256 values are
`a49d28749b39dbef08e86a7e5e9218180be370350ca66afaff4af840bf42ce5d`
and `701be50225e571031bdf98eb021511f020b9fb4df45e17c04377186a93864bd1`.
The official HHL app at pinned source `811c6e0` passed 21 operations against
the rebuilt production-handler virtual controller. The target images are
ignored qualification artifacts and were not installed.

This covers admission and queue invalidation, not atomic reply ownership
through a complete manufacturer command, encrypted authorization of the
legacy BLE token, live dongle/RF interoperability, or physical HHL behavior.
Sensitive wireless settings writes remain disabled.

## Manufacturer profile reply session

The ordinary `WEBUSB_ID_PROFILE` delayed acknowledgement now keeps the
requesting session ticket. A simulated same-USB-endpoint reconnect suppresses
the prior rename acknowledgement after the production profile task saves the
record; a new INFO request reads the saved name, and a later rename receives
only its own acknowledgement. The focused production WebUSB/profile/virtual
flash test passed under ASan/UBSan. The 15 existing profile handoff tests and
the pinned official HHL app's 21 browser-to-virtual-controller operations
passed. Default-off and combined opt-in RP2040 target builds passed at the
pinned timestamp; their UF2 SHA-256 values are
`b7139ea242bca43459e0b14851a698683801de5e24d603c10d5c28aaa8db6a20`
and `684572dc5f656ecb9468bf8ae4e8f403f219ae3e3d3993090bd1ed558197a023`.
The source is uninstalled. This change binds the reply; it does not cancel a
profile write already running when the link closes, and other manufacturer
reply paths still need the same audit.

## Long-running calibration and haptic confirmations

The manufacturer IMU calibration and one-second haptic test now capture the
requesting WebUSB session when they start. Their completion callbacks use
that ticket; a same-endpoint reconnect cannot receive the earlier success or
failure response. Other callers with their own callback retain the existing
callback path.

The production IMU/WebUSB/virtual-flash fixture passed two ASan/UBSan cases:
success, failed sensor reads, stale reply suppression and a fresh calibration
after reconnect. A separate ASan/UBSan host fixture mechanically extracted
the production haptic command and task bodies and passed stale, current,
duplicate-completion and non-WebUSB callback checks. The official HHL app
passed 21 production-handler virtual-controller operations, including IMU
success and failure. Default-off and combined opt-in RP2040 target builds
passed at `SOURCE_DATE_EPOCH=1798412810`; UF2 SHA-256 values are
`50bd883e06e8833ce277699ad48726834fc576e65acfef30c0c793c6e423f707`
and `f0d9dc6a022b4fdf34eca883e46924327c49323365fb76f20246f75c2812b949`.
These qualification images were not installed.

The operations themselves can still run to completion after the requesting
link closes. Immediate manufacturer read and command replies, transport
send/handoff overlap and live HHL Bluetooth interoperability remain separate
qualification work. This does not enable sensitive wireless writes.

## Restricted authenticated BLE settings route

The default-off secure GATT service now claims a generation-tagged WebUSB
reply sink only after its level-4 bond and nonce gate. It accepts optional
`0xB3`, `0xB4` and `0xB5` packets only when their matching build flags are
enabled. One packet is copied from the GATT callback into a bounded slot and
dispatched in the settings task; the reply returns through the captured
session. A missing reply times out after five seconds and fences later WebUSB
writes on that connection. Because a save may finish after the timeout, its
status is indeterminate until a fresh readback. The restricted sink has no
live input stream, and deferred confirmations drain without the readiness
wait used by input streaming.

The compiled production GATT fixture passed ASan/UBSan, including a queued
packet invalidated by transport handoff, 80-byte read fragments, refused
sensitive commands and timeout fencing. The production WebUSB fixture passed
ASan/UBSan and ThreadSanitizer, including a settings-only sink. The Swift
codec passed eight focused tests; full Swift and Mac/iPhone app builds and
the pinned HHL app's 21 production-handler virtual operations passed earlier
in this source change. Final ordinary and combined RP2040 target builds pass;
see [the service record](../enhancement/secure-ble-service.md) for hashes.
No new firmware was installed. Atomic sink claiming, live SMP/CoreBluetooth
pairing, cross-core send/handoff overlap, real HHL coexistence and a normal
native-app settings workflow remain unqualified.

## Captured-sink send continuation

Direct and deferred WebUSB replies now call the sink captured in their
session ticket. A handoff after the last session check can send to the old
static sink but cannot redirect that packet through a different transport's
new sink. A deterministic production WebUSB hook forced a handoff immediately
before direct send; the old sink received the packet, the new sink did not,
and the old generation became invalid. The WebUSB fixture passed ASan/UBSan
and ThreadSanitizer. Default-off and combined opt-in GCU 1 builds at
`SOURCE_DATE_EPOCH=1798412810` passed with UF2 SHA-256
`2278c9b80481ad92feb4c6bee11496132d502060ebfd2edfe3a1755d4ae1c315`
and `60559343f9f300b8d5e3ff04b916744ede070e22312b0fee87574f8d7cc21a8f`.
The pinned official HHL app again passed 21 virtual operations with the
rebuilt production handler. This does not make sink handoff atomic and does
not prove that a late call through an old BLE sink is harmless if that sink
reuses a mutable connection handle. No image was installed.

The opt-in secure-mode exit now stops WebUSB input streaming only when it
successfully releases its exact captured sink generation. A late exit from
an old session leaves a newer owner and stream untouched. The production GATT
fixture passed both close cases under ASan/UBSan. The affected combined GCU 1
target builds at `SOURCE_DATE_EPOCH=1798412810` with UF2 SHA-256
`0786ce17203469b573ae1ce9875ebb00b7d2701c8bffced0b95477010340deae`.
This is source qualification; no controller update occurred.

The WebUSB sink now optionally receives the captured session ticket at its
final reply callback. The secure sink uses it to reject a late old reply even
when a new BLE connection reuses that same static sink object. Existing
manufacturer USB, BLE and dongle sink callbacks retain their wire format and
legacy callback entry. A forced same-sink handoff immediately before send
was rejected by the new callback; a current-session reply succeeded. The
compiled production GATT and WebUSB fixtures passed ASan/UBSan, WebUSB passed
ThreadSanitizer, both target variants built, and the pinned HHL app passed
21 virtual operations. At `SOURCE_DATE_EPOCH=1798412810`, ordinary and
combined GCU 1 UF2 SHA-256 values are
`aedf57978a91cc309af363037c27a083c5b2826ad3582c5c989c6e6ba22cf9c6`
and `aeb1f470b5eb8f6a254dd9276f166fa11911a1767fd951b30fe3a5fd4e804e88`.
This closes the secure reply's same-sink generation check, not the separate
atomic sink-claim or live mutable-handle questions for other transports.
No firmware was installed.

Subsequent GCU-07 work atomically claims the sink generation before replacing
the owner and uses that claim for secure BLE enrollment. The concurrent
check/claim and stale-close cases now pass, while in-flight sends and
pointer-only legacy claims remain separate questions. See the newer
[atomic claim qualification](webusb-atomic-claim.md) for source revisions,
tests, resource figures and the uninstalled target hashes.
