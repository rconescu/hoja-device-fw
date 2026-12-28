# One-shot authenticated turbo edit candidate

The debug Mac/iPhone configuration view now offers an experimental turbo edit
over the separate, opt-in authenticated BLE service. The protected installed
`1798360006 / 0xB005` pair has no such service; no image or app was installed
on the owner devices during this work.

The owner must first read all nine manufacturer blocks and all turbo profiles
twice over the authenticated link, export both the private `.hjb2` and `.gctb`
backups, and explicitly confirm an edit. A fresh secure scan reads both again.
The exported `.hjb2` must match the fresh device-bound snapshot byte for byte,
including the gamepad MAC and firmware pair. The `.gctb` must match the fresh
turbo values. Only then does the app send one `0xB3` SET. It checks the
authenticated response sequence and status, acknowledges it, reads the four
profiles twice, and accepts completion only when both reads match the target.
After an attempted SET, any disconnect, timeout, rejection or mismatch reports
an uncertain outcome and requires a new read before retrying. No automatic
write retry is permitted. Manufacturer configuration and the standalone
recovery path remain separate.

Offline qualification:

- Three focused Swift tests passed: device identity, firmware and old-value
  gates; one authenticated SET/ACK and two readbacks; wrong-controller and
  changed-snapshot rejection. The full suite passed 76 Core tests with one
  owner-local skip and one Apple test.
- The compiled production GATT callback carried a queued `0xB3` SET result
  across its authenticated, ACK-held WebUSB route under ASan/UBSan. This
  fixture models the settings task's reply; the existing optional turbo
  virtual-flash suite covers durable value changes separately.
- The Mac app bundle passed local code-sign verification, and the unsigned
  arm64 iPhone bundle passed its SDK build and plist/binary checks.

The CoreBluetooth callback sequence, actual level-4 pairing, file export,
write durability, HHL coexistence, battery behavior and radio handoff have
**not** been physically tested. This debug-only app path and opt-in firmware
are not a deployable release feature. It does not change Switch 2 wake or the
Change Grip/Order reconnect candidate.

The app now builds every secure ACK from the exact request it just verified,
including PING and STATUS. The shared codec rejects a different nonce, a
malformed request, a non-reply operation, and any sequence other than the most
recent outgoing request. The affected 11 codec tests and full 77-test Swift
suite passed (one owner-local skip), and both release app bundles built. This
is source-level callback hardening; it does not establish live BLE behavior.
