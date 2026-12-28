# Opt-in authenticated BLE enrollment candidate (GCU-07)

The release Apple app view now offers a manually started, read-only secure
diagnostic with the existing probe's default request set: nonce, ping, status,
identity and one manufacturer configuration block. It displays the firmware
pair and battery status. The existing optional authenticated editors are now
also compiled into release apps behind a default-closed experimental
disclosure. Closing that disclosure returns the next scan to the read-only
default, even if the optional toggles retain their prior values. Edits still
require fresh checked private backups, explicit confirmation and target
readbacks. Connecting may create a durable LE bond even when no settings
write is requested. The earlier debug-only descriptions below are historical.
This is source and build qualification only; the installed pair has no secure
service, and physical Apple pairing remains unverified.

The current source-only read-only firmware-pair operation is qualified in
[the identity receipt](../qualification/secure-ble-identity.md). It has not
been installed on the controller.

The protected installed `1798360006 / 0xB005` pair is unchanged. The
`GCU_SECURE_BLE_CONFIG=1` build flag is experimental, requires all three pinned
FLOSS patches, and is **not** a deployable configuration service. No persistent
firmware write or physical radio test has occurred for this candidate.

The debug Apple probe now has an optional complete manufacturer-settings
read: it collects all nine blocks twice, checks every indexed chunk and
block CRC, and offers the existing device-bound private `.hjb2` export only
after both passes match. The compiled production GATT callback and Swift
codec each passed the 240-slice sequence offline. See [full-settings read
qualification](../qualification/secure-settings-read.md). This does not
establish live Apple pairing, transfer timing or secure write behavior.

A debug-only one-shot turbo edit now uses this read path as an identity gate:
both private archives must have been exported, fresh authenticated reads must
match them, and the app checks a single B3 SET result followed by two target
readbacks. A disrupted SET is not retried. The compiled GATT callback and
Swift transaction tests pass offline, but live BLE writes and HHL coexistence
remain unverified. See [secure turbo edit qualification](../qualification/secure-turbo-edit.md).

The candidate registers a second GATT service before radio start, preserving
the legacy HHL service's UUID, attributes and handle order. Its service UUID
ends in `9e20`; a nonce read ends in `9e21`; a command write ends in `9e22`;
a single result readback ends in `9e23`.
Both characteristic callbacks require a confirmed durable level-4 link when
mode is active. Their attribute table permissions are plain read/write so
FLOSS reaches the callbacks first: outside explicit mode they return
read/write-not-permitted, which does not trigger SMP pairing. Inside mode,
unauthenticated access returns an authentication error and FLOSS requests
security. This follows the pinned FLOSS ATT dispatcher and passes a three-case
FLOSS simulator suite; actual Apple retry behavior remains unverified. The
build advertises this service for 30 seconds after HOME + Start + Select are held for two
seconds with no gameplay link, HHL beacon or configuration client. The HHL
Start + Select chord remains available without HOME. The candidate snapshots
the effective SMP policy, asks for keyboard-only authenticated LE Secure
Connections with a 16-byte key, and restores the prior policy on exit.

For a new LE pairing, the central displays six digits. The proposed controller
entry maps 0–9 to A, B, X, Y, D-pad Up, Down, Left, Right, L and R; HOME cancels.
The entry times out at 25 seconds. FLOSS must report a durable level-4 bond
before a session can proceed. Whether macOS or iOS actually presents this
input flow with the original ESP32 remains a physical test, not an offline
conclusion. The separate HCI `LE_Rand` request supplies a nonzero eight-byte
nonce; a level-4 read returns it, and a write must then contain that nonce
and a strictly increasing sequence. The accepted requests are PING, read-only
STATUS and IDENTITY, indexed read-only CONFIG_CHUNK and a restricted WebUSB packet; an ACK
acknowledges each response. Only the opt-in WebUSB packet can change settings.
The callback refuses the nonce until FLOSS reports a durably saved level-4
new bond or a level-4 reconnect with an existing bond. Encryption during
first-pair key distribution alone does not pass this gate. A failed bond save
or later security downgrade closes the mode. A valid PING has exactly one
14-byte readback containing the same version, nonce and sequence. STATUS returns
the same 14-byte header followed by three bytes: flags (battery present,
external power, charging, charge complete, gauge present in bits 0–4), cached
display percentage, and cached raw percentage. `0xFF` means unavailable for
either percentage. Both snapshots are cached; STATUS does no ADC or flash work
on the ATT callback. The result
attribute can hold a frame up to 80 bytes, and
supports ATT Read Blob offsets, including a zero-byte read at the end of an
exact MTU multiple. Another request is rejected until a sequenced, level-4 ACK
names the pending response sequence. The ACK consumes its own command sequence
and clears that one reply; a wrong target leaves the reply intact. This avoids
discarding a reply after the first fragment of a multi-read exchange. A reply read after session
expiry fails and mode exit erases the pending reply. The WebUSB route admits
optional turbo (`0xB3`), RGB (`0xB4`) and face sequence (`0xB5`) handlers when
their separate build flags are enabled. It also admits the existing read-only
console-host metadata request (`0xB1`, version 1, exactly three bytes) when
host configuration is enabled. The 17-byte response can contain a console
address and classification but no pairing key. Malformed versions and trailing
bytes are rejected. `0xB2` host edits are admitted only with their saved-address
guard when both host flags are enabled; the four-byte automatic choice has no
slot to guard. Shorter legacy slot-edit forms remain rejected. Manufacturer
block writes and firmware updates remain rejected. The opt-in `0xB6`
saved-profile read and guarded `0xB7` inactive-profile restore are now admitted
only when their separate firmware flags are enabled; see the [source-only route
qualification](../qualification/secure-profile-route.md). The debug native app
now has a read-only B6 backup path that reuses the manufacturer profile
transaction; see [its qualification](../qualification/secure-profile-read.md).
The ordinary profile editor and restore client still use the manufacturer
bearer. A separate debug-only [guarded restore client](../qualification/secure-profile-restore-app.md)
now uses B7 after fresh private-backup and active-profile checks. The secure
route also admits only the read-only manufacturer profile
INFO request for index zero; the debug app compares two authenticated replies
after its saved-profile backup. See [active-profile qualification](../qualification/secure-active-profile.md).
There is no general settings or notification path yet.

The shared Swift codec carries this authenticated host read and decodes the
existing host header. The debug Apple diagnostic reads the complete list twice
and publishes only matching rows, without displaying addresses in its view.
Ordinary native-app host management has not migrated to the secure service:
the legacy token path still exposes `0xB1`, and no live Bluetooth exchange
has been qualified. The manufacturer service and installed firmware remain
unchanged.

The guarded `0xB2` source gate is [qualified separately](../qualification/secure-host-control.md).
A debug-only authenticated host-selection flow now uses that gate after a
fresh complete host-list comparison and requires two readback passes; see
[its qualification](../qualification/secure-host-selection.md). The ordinary
app has not moved host edits to it, and the source-only build is not an
installation image.

CONFIG_CHUNK (operation 5) takes `[block][part]` after the 14-byte command
header. It uses the existing manufacturer configuration block pointer and
length; the response repeats the authenticated 14-byte header, then carries
`[block][part][status][total length u16 LE][CRC32 u32 LE][count][up to 32 data bytes]`.
Status 0 means a valid chunk, 1 an unknown block and 2 an invalid index. The
index equal to the number of chunks is a zero-byte end marker. Each bounded
slice requires a sequenced ACK. By default the debug Apple probe reads the
complete gamepad block, checks order, size and CRC, reports only its length
and clears its in-memory copy when done. An explicit option reads all nine
manufacturer blocks twice and offers a private bound archive. It does not
change settings. A concurrent
USB or firmware task could change a live block between chunks; the client
detects a changed CRC or final mismatch and refuses the transfer. This is not
an atomic snapshot. Live CoreBluetooth long reads and manufacturer coexistence
still require hardware qualification.
IDENTITY (operation 6) has no payload. Its exact-session, ACK-held result
returns the RP2040 build timestamp (u32 little endian) and the cached ESP32
version (u16 little endian). The handler performs no radio probe or flash
read in the ATT callback. The debug Apple diagnostic checks that both are
nonzero, displays the pair and then acknowledges the result. This helps bind
future private backups to a firmware pair; it is not proof of the installed
radio image, and live CoreBluetooth exchange remains unverified.
When this experimental build flag is enabled, vendor extension packets
`0xB2`–`0xB7` are refused on the legacy token BLE channel and remain available
over USB. Manufacturer HHL packet IDs still use the legacy channel; that
channel's token is not BLE link encryption and must not be described as such.
The secure connection also remains barred from legacy HHL writes until its
asynchronous disconnect event, even if the secure-mode timeout has elapsed.
An isolated CoreBluetooth probe in the shared Apple app library scans only the
new service, reads its nonce (allowing the OS to request pairing), sends one
sequenced PING with a response, reads and acknowledges its result, then reads
and acknowledges the cached STATUS and gamepad-block chunks before disconnecting.
The optional full-settings path reads the identity first and then every block
twice before disconnecting.
An explicit debug-only option additionally reads the RGB header, ordered
rules and low-battery threshold twice through the
restricted WebUSB route, retrying only ATT "insufficient resources" responses
while a delayed result is pending. It ACKs the verified response and never
sends a settings write. The live Apple retry sequence is not yet simulated or
physically tested.
The bounded full-rule reader and its source qualification are recorded in
[the RGB receipt](../qualification/secure-rgb-read.md).
The same debug probe can optionally read the turbo settings twice and offer
a checked local `.gctb` backup; see [the turbo receipt](../qualification/secure-turbo-read.md).
An Apple-specific unit test now confirms that the diagnostic retries only
ATT `insufficient resources`, stops after 30 attempts, and fails promptly on
permission or unrelated errors. At that checkpoint, the full Swift suite
passed 63 core tests (one owner-local package test skipped) plus this Apple
test. Both release app bundles rebuilt. Later full-settings tests and builds
are recorded in [their receipt](../qualification/secure-settings-read.md).
This tests the retry decision, not CoreBluetooth scheduling
against an actual peripheral.
It is deliberately not wired
into the normal HHL configuration view while the secure service is absent from
installed firmware. A successful future PING would establish a narrow live
transport check, not full settings interoperability or level-4 security by
client-side observation alone.
The debug builds of the shared Mac/iPhone view expose this probe behind an
explicit experimental section; release views do not show it. Both debug and
release app products compile. A live probe is still pending authorized
opt-in firmware and an owner-attended pairing session.

`test-secure-gatt-source.sh` compiles the production GATT callbacks with
ASan/UBSan and virtual radio/policy hooks. It verifies level-3 rejection,
level-4 nonce read, PING, cached STATUS including absent-gauge handling,
indexed block reads at 65- and 2,048-byte boundaries, fragmented single-slot
readback and ACK, replay rejection, refusal of a sensitive WebUSB
packet, HHL write refusal during secure mode, chord separation, timed policy
restoration, gameplay conflict shutdown, rejection of HHL writes during the
disconnect window, and HHL pairing availability after that link closes. The
pinned FLOSS simulator separately verifies pre-handler authenticated attribute
rejection, explicit-mode callback admission, and Read Blob behavior for 44-byte,
56-byte and exact-22-byte results at the default MTU. The production GATT
source test exercises a 56-byte maximum configuration chunk; the pinned FLOSS
dispatcher separately simulates its ATT fragmentation. An opt-in RP2040
target build with patches 1–3 passes. The initial seven focused Swift codec tests and
debug/release Mac and iPhone builds pass. These tests do not emulate actual Apple pairing, radio concurrency,
LED feedback or the ESP32's live HCI random result.
The callback test now also runs 50,000 deterministic mutated frames under
ASan/UBSan. Only the inserted exact, in-sequence PINGs advance the session;
none of the secure traffic enters the manufacturer WebUSB queue. This is
parser fault coverage, not a substitute for live Bluetooth security testing.

A second LE central arriving while a secure client is connected is now
explicitly disconnected rather than silently left outside the tracked session.
The production callback sanitizer harness checks the rejection and that the
first handle is not replaced. The task retries a refused HCI disconnect at
most once per second while the second FLOSS slot remains open, including after
the secure mode closes; it bars a new secure mode until that slot clears. The
sanitizer harness injects a refused command, retry and eventual disconnect.
A live radio test is still needed to verify actual controller event timing.
The Apple probe now ignores
stale callbacks from a canceled or previous peripheral instead of failing the
active attempt. Mac and unsigned iPhone release builds pass this change; live
CoreBluetooth callback ordering is not emulated by those builds.

FLOSS's SMP policy is global; SInput can change it when its pairing state
changes. The secure mode now checks that its effective policy is still the
one it installed before admitting any nonce read, command write or reply
read. A changed policy closes the mode. Exit restores the prior snapshot only
if the secure mode still owns the effective policy, so it does not overwrite
a newer SInput setting. The production callback harness injects that policy
change and checks request refusal, immediate closure without another passkey
reply, and non-overwrite under ASan/UBSan.
This is a source-level ownership check, not an atomic compare-and-swap across
tasks; concurrent real-radio ordering still needs hardware qualification.

The current opt-in target build passes with the sequenced PING/ACK readback.
Its GCU 1 BIN SHA-256 is
`c4921a71363113537547f1ad03983cf09096f820c5f337b9e76456fe0da7b7b4`.
The opt-in GCU 1 link uses 436,236 bytes of application flash and 131,124
bytes of RAM according to the RP2040 target build; these are linker estimates,
not runtime high-water measurements.
Two independent staged builds at `SOURCE_DATE_EPOCH=1798412810` produced
byte-identical opt-in GCU 1 UF2s, SHA-256
`017cd7a0d2d0818d87a6e523c5d18c65f8138a9a59ce6a5d1f1e0ee5fbb8754e`.
Their BIN checksums both matched the value above. Build products remain in
ignored local qualification directories; they are not an approved release.
After the second-central rejection and bounded retry changes, an incremental
opt-in target build at the same source-date epoch passed with GCU 1 UF2
SHA-256 `fe84f0d2b9ed8bf15b2d07c0dae049aeb02909d82af91f699e1329511e71e40f`
and BIN SHA-256
`6e0b76435042df3a004ff9c3f6703ce5cd5c1f75e9a87c96882ffd515434eb6d`.
The policy-ownership follow-up target build passed with GCU 1 UF2 SHA-256
`394a6a5e869d935ba2406049a8d9b48989f81305413171ad04be8eefcd485035`
and BIN SHA-256
`467d88fe61fc6dbca03f150842977d1f5caee614a38a7a86658b93d6afb4219d`.
After immediate policy-loss closure, the opt-in GCU 1 target build passed with
UF2 SHA-256 `d8b1a220a6215fac8ecdb0a2de597d8022d002c23738eba4b65c0b22478974d0`
and BIN SHA-256
`cff39ab6ac3564da4992dd4426b8efd6076e53466f713a999708331c66ed2ddd`.
The PING/ACK follow-up target build passed with GCU 1 UF2 SHA-256
`dfcdfe2cac6c7ef3206714c231b2dccab9cab9c55b7143cff3cf3d387de40f79`
and BIN SHA-256
`1a8ea461875f76539813e868704b000d212239271bdc15175fd55033f8d5f0cc`.
The read-only STATUS follow-up build passed with GCU 1 UF2 SHA-256
`66fa77a1d86a8b0b2fe1990b3e73a12cd01709dd2d52d80851b17166a4c903ce`
and BIN SHA-256
`feb0dfd2b8209116e2a8a17e63f137cea1b1bbb68d06f123c1bdad43d5fb9b49`.
The production callback and command module passed ASan/UBSan; the full Swift
suite passed 60 tests with one owner-local skip; Mac and unsigned iPhone app
bundles built. The debug Apple probe now reads and acknowledges the status
snapshot after its PING exchange; live CoreBluetooth behavior remains untested.
The CONFIG_CHUNK follow-up build passed with GCU 1 UF2 SHA-256
`7c00edd329153d742c0c090c08fee987462fab102828823d5b5f645c128ba6f1`
and BIN SHA-256
`f302106fe05120713229d87ca8a4ae91668793f3cc78082c9443e11b20653216`.
Its GCU 1 link estimate is 131,216 bytes of RAM, not a runtime peak.
The production callback passed ASan/UBSan and the full Swift suite passed 62
tests with one owner-local skip. Mac and unsigned iPhone app bundles built.
This latest build supersedes the earlier hashes for source comparison. None
has been staged as an installer image or physically validated.
The preceding default-off target build passed at GCU 1 BIN SHA-256
`afeccdfbe2d364c9bbdb6535264065dd7d454b3189303e6b0cf0330f35acdf42`.
These are local qualification artifacts, not release or installation images.

Before a deployable configuration service: qualify exclusive sink ownership
across concurrent transport handoffs, complete the Mac/iPhone write workflow,
test physical LE pairing, bond persistence, HHL coexistence and Switch 2
wake/gameplay, then review recovery and obtain separate installation
authorization. The current candidate remains opt-in source only.

A [source-ownership prerequisite](../qualification/webusb-source-ownership.md)
now prevents queued USB, legacy BLE or dongle commands from running after a
different transport owns WebUSB replies. The restricted WebUSB route copies
one authenticated packet out of the GATT callback, dispatches it on the
settings task and binds its immediate or delayed reply to the captured sink
generation. A five-second missing-reply result fences further WebUSB writes
for that session; status 2 means the write outcome is **indeterminate** and
requires a later readback. The route has no live input stream. It is not an
atomic sink claim across task/core handoff, and a client workflow has not yet
been exercised on real radio hardware.

The production GATT source fixture passed ASan/UBSan for B3/B4/B5 admission,
legacy and sensitive packet refusal, 80-byte result fragmentation, missing
reply timeout, and a competing transport taking the sink before dispatch.
The production WebUSB fixture passed ASan/UBSan and ThreadSanitizer for
session generation, deferred replies and a settings-only sink without input
streaming. The Swift codec passed eight focused tests, including maximum reply
size and timeout status. The ordinary and fully opted-in RP2040 target builds
passed at `SOURCE_DATE_EPOCH=1798412810`; their GCU 1 UF2 SHA-256 values are
`366199e01eaaa40170958eb8d931c75ac54669328d6f72f9dec8e10577e12f5a`
and `7ccf5cd44b64bc94f8f652b804cc6b128bc54f8cf0b30faf5da9d4b926efc528`.
These are ignored source qualification artifacts, not approved installer
images. Live CoreBluetooth behavior, actual command completion timing and
simultaneous USB/radio ownership require physical qualification.

A later send-site guard pins direct and deferred replies to their captured
sink instead of rereading the global sink pointer. The latest ordinary and
combined GCU 1 UF2 hashes are
`2278c9b80481ad92feb4c6bee11496132d502060ebfd2edfe3a1755d4ae1c315`
and `60559343f9f300b8d5e3ff04b916744ede070e22312b0fee87574f8d7cc21a8f`.
This is still a source-only candidate; a same-sink connection reuse and
concurrent ownership change remain unqualified.

The secure link now clears the generic input-stream state only when it
releases its own sink generation. The combined target build after that change
has GCU 1 UF2 SHA-256
`0786ce17203469b573ae1ce9875ebb00b7d2701c8bffced0b95477010340deae`.

The secure reply sink now receives the original session ticket at its final
send callback. It rejects a delayed reply from a previous link even if the
same static sink pointer has been reclaimed. The current ordinary and
combined GCU 1 UF2 SHA-256 values are
`aedf57978a91cc309af363037c27a083c5b2826ad3582c5c989c6e6ba22cf9c6`
and `aeb1f470b5eb8f6a254dd9276f166fa11911a1767fd951b30fe3a5fd4e804e88`.
These builds remain uninstalled; physical secure pairing and normal app
write operations are still unqualified.

The next source revision atomically claims the WebUSB sink generation during
secure enrollment, then changed ordinary BLE and dongle stop paths to release
their captured session instead of matching only a reusable sink pointer. The
production GATT interloper and reused-pointer cases, WebUSB concurrency
campaigns, HHL virtual app and target builds passed. The latest protected and
combined opt-in UF2 SHA-256 values are
`ec8302a9b76987e1290575c52d87834f98a4bfecf7cefe1ca325fde4215dda80`
and `aeea85e04f4d9103aa0486b70ccbf61a2932d0d49d280135b4f8c4c7a625a85e`.
No image was installed. In-flight transport sends, live Apple pairing and
authenticated optional write UX remain open. See
[atomic claim qualification](../qualification/webusb-atomic-claim.md).

Ordinary BLE and dongle reply sinks now reject old session generations at
their final send callback as well as their close. An extracted dongle callback
test forces a handoff inside its bounded send wait; stale delivery is rejected.
The current uninstalled protected and combined UF2 SHA-256 values are
`7b8de72928c4350e3ab89620d17109bbadb558ffee7734ba0831bb540309fb67`
and `98eac7de6d3e08121d1733264bb9be45dd12e8012529dd27cda441a26e3f814c`.
Live radio delivery and a packet already admitted to the controller queue
remain physical qualification boundaries.
