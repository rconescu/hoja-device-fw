# Native configuration application foundation

The release Mac and iPhone source views now expose a manually started,
read-only check for the separate opt-in authenticated BLE candidate. It scans
only when requested, connects to the selected device, then runs the existing
nonce, ping, status, identity and one manufacturer-block read path. It shows
the verified firmware pair and cached battery status. The check does not send
settings writes; a first Bluetooth connection may create a persistent LE bond.
Both release and debug views show the candidate's exact six-digit controller
button-entry map and 25-second timeout from the production handler.
The existing authenticated host, saved-profile, RGB, turbo and face-sequence
editors are now available in release app builds behind a default-closed
"Show experimental settings editors" disclosure. Closing it makes the next
scan use only the read-only default request set, even if optional read toggles
were previously enabled. The editor transactions still require the checked
private backups, explicit confirmations and two readbacks. The protected
installed firmware has no secure service, so a live check requires a separately
authorized candidate installation. Release bundles compile; Apple pairing,
radio coexistence, export UX and physical edit persistence remain unverified.

## Current qualification boundary

This document includes chronological implementation notes below. The protected
installed controller pair is RP2040 `1798360006` and ESP32 `0xB005`; later
source-only features described here are not installed merely because their
apps and firmware compile. The native Mac and iPhone apps now include guarded
manufacturer block editors for supported settings, including deadzones,
analog curves and restricted one-notch output angle, output distance and snap
width controls. Those editors require a
device-bound private backup, explicit confirmation and verified readback;
see [notch tuning qualification](../qualification/native-notch-snap.md) and the
[authoritative roadmap](../development-roadmap.md). Full arbitrary calibration
map editing, live BLE operation, signed iPhone installation and physical
manufacturer interoperability remain unqualified. Historical test counts and
firmware versions below describe the checkpoint when each feature was added.

The existing HOJA firmware already exposes an explicitly opened BLE configuration beacon (Plus + Minus), a six-button pairing code, saved app tokens, and the same WebUSB configuration packets used by the official HHL application. This enhancement reuses that service rather than adding a parallel unauthenticated gameplay-facing service. Its UUIDs, frame types and nine configuration block sizes were checked against `ble_config.c`, `webusb.c`, `settings.c` and `settings_shared_types.h` at library revision `385a786`.

[`HojaConfigCore`](../../apps/HojaConfig) is a Foundation-only Swift package for iPhone and macOS. It parses authentication, code entry, token, configuration, live input, link and update-status notifications with strict lengths; it gates configuration packets on successful authentication; and it assembles or writes the existing 32-byte HHL configuration chunks without altering the manufacturer format. App tokens are returned to the caller for future Keychain storage and are not logged or saved by the package. Eight Swift tests passed on macOS, including all nine configuration blocks, truncated/conflicting chunks, invalid frames and rejected-token access.

`HojaConfigApple` compiles on macOS with an explicit, bounded CoreBluetooth scan and controller selection, service/characteristic checks, pairing and token authentication, a two-second connection keepalive, Keychain token storage scoped to the selected peripheral, a read-only HHL block request, and a shared SwiftUI view. Raw settings and token bytes are never shown by the view. Guarded manufacturer block editors now use a bound owner-private active-settings restore; firmware update frames remain unavailable in the native app. The Apple target compiled with Xcode 27.3.

The macOS target builds into an ad hoc signed `.app` with `NSBluetoothAlwaysUsageDescription` via [`build-mac-app.sh`](../../apps/HojaConfig/build-mac-app.sh). `plutil` and strict code-signature verification passed on the built bundle. This avoids the unbundled Swift-script privacy crash, but the Mac app has not been launched against the physical GCU and its Bluetooth permission/connection flow remains unverified. It is not notarized for distribution.

The same view and BLE client also compiled as an arm64 iOS 17+ SwiftUI executable against the iPhoneOS 27.3 SDK, and its iOS Bluetooth usage plist passed validation. It is not yet an installable signed iPhone app: Xcode app packaging, provisioning and on-device BLE qualification remain. The Mac app has a separate [firmware plan and owner-guided update](native-installer-plan.md) tab that reuses the standalone kit's checksum and compatibility checks and can open its independent Terminal update and recovery launchers. App-driven physical updates and recovery still need independent qualification. The official HHL configuration path remains the normal configuration method until the native clients are physically qualified.

The active CoreBluetooth client now ignores connect, disconnect, discovery,
notification and write-acknowledgement callbacks unless they belong to its
current peripheral and expected characteristic. A late acknowledgement from
an earlier connection must not advance a guarded settings or profile restore
on a different connection. The full shared Swift suite passed 59 tests with
one owner-local package test skipped; the ad hoc Mac and unsigned iPhone
release bundles compiled. These tests compile the client but do not simulate
CoreBluetooth's real callback ordering; live disconnect/reconnect during an
in-progress edit is still an app qualification case. The installed controller
was not accessed for this change.

Manufacturer block reads, host/profile/optional-setting reads, twice-read
private backup capture, saved-profile backup/restore, bound settings restore
and firmware-identity refresh now share one pending-operation gate in
the native client. It includes
profile switches and renames, host priority, RGB threshold, optional edits,
outstanding acknowledged writes and the earlier read/restore states. Previously
those entry points had different exclusion lists; for example, backup
capture could start while host priority was being saved, and an identity
refresh could clear a pending face-sequence edit. The new gate rejects
that overlap before sending a block request or any restore write. An internal
RGB edit readback retains its own path after the edit acknowledgement; it does
not reopen the public read gate. The official
HHL application and controller firmware are unchanged. Live CoreBluetooth
callback ordering and a physical edit/backup attempt still require validation.

The remaining public host, profile, turbo, face-sequence and RGB edit entry
points now use this same gate. This removes their separate, incomplete busy
lists, so an unrelated pending command blocks a second edit before it sends.
The source change does not alter any command encoding or saved settings.
The app now times out after 20 seconds if connection, service discovery or
notification setup does not complete. It also caps pending acknowledged BLE
writes at eight, so a lost acknowledgement cannot grow the queue without
bound. Mac and iPhone release bundles compile with these guards. Their exact
timeout and queue behavior still need a live CoreBluetooth fault test.

## Optional host metadata extension

The GCU build option `GCU_HOST_CONFIG=ON` enables WebUSB command `0xB1` in the existing configuration transport. A three-byte request `[0xB1, 1, index]` returns 17 bytes: ID, version, status, count, selected slot, requested index, six-byte host address, confirmed console type, wake strategy, associated profile, priority and evidence type. Index `0xFF` requests only the header; an absent or invalid database returns status 1 with zeroed data. Invalid indexes return status 2. The Classic link key and native Switch 2 bond are never included. Trailing request bytes and unsupported versions receive no reply. The command does not change the manufacturer's nine config blocks, pairing state, selection or gameplay path, and the build option is off by default.

The shared Swift model validates the fixed length, version, status and metadata consistency, and the Mac/iPhone view can read metadata through the authenticated BLE configuration session. It shows console type and profile, not the full host address. On older firmware without the extension, the client times out after three seconds and reports that it is unavailable. The client still has no host editing or firmware-write operation. The production C encoder passed an ASan/UBSan storage test, the Swift decoder passed malformed-reply tests, and an RP2040 build with the established power-on wake flags plus `GCU_HOST_CONFIG=ON` linked successfully (flash 435,924 / 978,944 bytes; RAM 132,804 / 262,144 bytes). Actual USB/BLE packet exchange and HHL interoperability await physical qualification. No enhancement image has been installed.

The native client uses manufacturer WebUSB command `0x07` INFO to read the four existing HOJA settings profiles. It decodes the active slot and bounded 24-byte name, substitutes a safe label for malformed names, and publishes a list only after all four replies agree on the active slot. A source-only manual profile switch uses the manufacturer's `0x07` SWITCH command after owner confirmation. The controller saves the profile being left and replies after the operation; the app then requires two matching complete INFO passes showing the target active before reporting success. Timeout, a busy/failed acknowledgement, changed names or active slot, or a disconnect leaves the result unverified and requires a fresh read. A switch clears held active-settings and saved-profile exports; a later metadata read does the same if it detects a changed active slot. No parallel profile store is introduced. The 44 shared Swift tests and both native app builds pass. Actual BLE exchange, profile persistence and possible configuration-session interruption during a switch remain physically unverified.

The optional host extension now has a read-only capture-status request (`0xB1`, version 1, index `0xFE`). It reports whether a completed Classic pair was queued, saved to ID 5, failed there, or failed at the HHL global-settings write. The native view can request this status after explicitly opening the authenticated BLE configuration session; no link key is returned. Thirteen Swift tests pass, including malformed status replies. The HHL browser application again passed its 21 virtual-controller checks after this extension. The status has no history after power loss, and the native client has not yet been tested against the physical radio.

The shared Swift package encodes optional `0xB2` host controls and checks their acknowledgements. The Apple apps expose owner-confirmed selection and owner-provided console classification. Classification includes the expected saved host address so a changed slot is rejected by firmware before write. Clearing classification preserves the bond and leaves wake disabled. The production command is disabled by default; its durability and failure paths passed stateful virtual-controller tests. Physical BLE exchange and live selection remain open.

The apps also expose an address-guarded automatic retry priority for each saved host. The editor accepts `0`–`3`, requires a current complete host list, an operation-5 acknowledgement and two matching row reads, and clears the list on an uncertain result. The HHL legacy host is always first; this edit orders only other saved hosts on the next connection. Shared Swift host tests, both release app builds and production-handler virtual persistence/failure cases pass. No physical app exchange or multi-console timing trial has run.

## Private configuration backup

The opt-in [saved-profile snapshot](native-profile-snapshot.md) command reads all four durable HHL profile records without switching the active profile. The native apps can verify them twice and export a device-bound private `.hjpf` archive on a future firmware that enables `0xB6`. A separate source-only [inactive-profile restore](native-profile-restore.md) uses `0xB7` to stage and verify one inactive record. The installed firmware lacks both extensions, and the independent private ROM top-area backup remains required for full recovery.

The native app reads the nine active HHL settings blocks over the authenticated configuration session. The original `HJBK` version 1 codec records exact block IDs and lengths with SHA-256; its decoder remains available for old files. New exports use a bound `.hjb2` wrapper containing the firmware pair, controller base MAC and checksummed `HJBK` payload. Both full reads must agree before export. The source-only restore workflow requires a saved current backup, imports a matching bound file, rechecks current settings twice before any write, stages only changed blocks over serialized BLE writes, verifies each before `SAVE_ALL`, and then requires a successful save acknowledgement and two full matching reads. See [active-settings restore](native-settings-restore.md) for scope, failure behavior and evidence. These files can contain private calibration and host data and must stay outside public repositories. They do not contain inactive profiles, the optional host database or native bond records. Physical BLE and restore behavior remain unverified; the independent recovery kit remains authoritative. Neither app writes firmware.

`build-ios-app.sh` now creates a validated unsigned arm64 iPhone `.app` in the ignored build directory using the installed iPhoneOS SDK. The Mac script still produces and verifies an ad hoc signed bundle. Their development bundle IDs are under `com.rconescu.gcuconfig`, distinct from manufacturer apps. The iPhone bundle is not installable until it is signed with the owner's development identity and a suitable provisioning profile; neither app has been launched against the physical controller.

## Read-only live diagnostics

The shared client now displays the authenticated configuration BLE link interval, latency and MTU from the existing `0x87` notification. A button sends the manufacturer's `0x06` read-only update-info request and displays its battery percentage, update support and battery eligibility from `0x88`. It does not send update begin/data/finish frames or interpret the configuration BLE interval as gameplay latency. The decoder rejects unknown versions, flags and out-of-range battery values, accepts `0xFF` as unavailable, and times out without changing controller state if no reply arrives. Sixteen Swift core tests passed. Physical BLE/authentication and battery accuracy still need device verification.

The optional `0xB3` turbo extension has a strict shared Swift codec. It requests all four profile settings twice through the existing authenticated configuration session, compares the two reads, and offers a private `.gctb` export only after both firmware versions have been read. The checked backup format is byte-for-byte compatible with the independent Mac helper. A per-profile editor can send one SET only after a successful file export, exact backup/current-settings/firmware identity match, valid values and explicit owner confirmation. It requires a matching acknowledgement and two matching full readbacks before reporting success; timeout or disagreement clears the editable snapshot and requires a fresh read. Profile 1 cannot enable automation. The protected installed `1798360006` firmware has no `0xB3` extension, so this editor cannot modify it. Twenty-two Swift core tests passed, and both Mac and unsigned iPhone bundles built. Physical BLE exchange, export UX and actual setting persistence remain unverified.

The optional `0xB4` RGB rule extension has a strict shared Swift decoder. It requests the rule count, then each rule in order, rejecting malformed masks, reserved bytes, unsupported versions and out-of-range colors or groups. The same three-second unavailable timeout applies on older firmware. The native apps can add a background rule, change the color, priority, or required condition and single-profile choice of an existing rule, or delete one after a twice-read `.gcrb` export, explicit confirmation, a matching acknowledgement and two full readbacks. The condition/profile editor preserves exclusion conditions, color, priority and LED group, and refuses a conflicting condition. CLEAR and full archive restore remain in the independent Mac helper. The protected installed `1798360006` firmware has no `0xB4` extension. The 53-test Swift core suite passes with one owner-local kit test skipped. Physical BLE exchange, export UX and LED behavior remain unverified.

The optional `0xB5` face-sequence extension uses the same authenticated configuration transport. The shared Swift codec strictly validates the four 36-byte canonical records and the independent Mac helper's checksummed `.gcsq` backup format. Both native views read all four profiles twice, offer a private export, and provide a bounded eight-step face sequence editor for profiles 2–4. The editor preserves every step when loading a record, enforces the 2,000 ms total and permits removal or addition of steps. Editing requires the exact exported backup and firmware pair, explicit owner confirmation, a successful controller acknowledgement and two matching readbacks. Profile 1 cannot enable automation. The protected installed `1798360006` firmware has no `0xB5` extension; a read should report unavailable after the bounded timeout. The 29 shared Swift tests pass, and the Mac and unsigned iPhone release app bundles compile. Physical BLE transport, export UX, power-cycle persistence and on-device behavior are unverified. The independent recovery kit remains the rollback route; these apps do not perform firmware writes.

The optional `0xB2` host control can select automatic mode or one enumerated host slot. Manual selection carries the expected saved address; the queued task rejects a changed slot before writing. The client verifies two selection headers and two selected-row addresses, then refreshes its cached host list. It can also save an owner-provided Switch 1/Switch 2 classification and matching or disabled wake preference, or clear a prior classification. Classification carries the slot's expected address and never changes the pairing key, profile or selection. The client waits for the deferred settings-task acknowledgement and reads the affected row twice, requiring the same address and surrounding fields. Uncertain results clear the editable host snapshot until a fresh read. The 54-test Swift suite and both release app builds pass; the installed firmware lacks this enhancement command. The workflow has not been tried over physical BLE or against two consoles.

The shared Swift core encodes the optional RGB PUT/DELETE/CLEAR commands and validates their acknowledgements; the apps use guarded PUT and DELETE. The core also encodes/decodes the same checksummed `.gcrb` archive as the independent Mac RGB recovery helper; a cross-language fixture matches byte for byte. A common chunk assembler now reads HHL configuration and static blocks, and the apps can request the GCU's RP2040 and ESP32 version reports over the authenticated session. To export RGB rules, the app requires that firmware pair, reads every rule twice, compares both complete passes and then offers a private `.gcrb` file. It clears partial results on timeout or mismatch. The full Swift core suite and both Apple app builds pass. Actual CoreBluetooth exchanges, exported file UX and optional-record restore have not been physically tested.
