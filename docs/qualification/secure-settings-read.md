# Authenticated full-settings read candidate

The debug Mac/iPhone probe can optionally read all nine manufacturer settings
blocks over the separate authenticated BLE service. It reads the authenticated
firmware pair first, then collects the blocks in manufacturer order twice.
Each 32-byte wire slice is checked for block, part, length and a full-block
CRC. The second complete pass must match the first before the app can export
the existing device-MAC/firmware-pair-bound private `.hjb2` archive. The
existing one-block diagnostic remains the default. No settings write is added.

The archive contains calibration and device identity. The app offers a local
export sheet only; no archive or pairing material is committed or uploaded.
The debug UI displays completed blocks out of 18 during the two passes so a
long transfer is visibly progressing; the stop control remains available.
Stopping the probe, losing the link, a changed block, wrong length/order or an
invalid device MAC discards the incomplete read. The secure service is opt-in
source code and is not installed on the owner's controller.

Offline qualification at this source revision:

- Four focused Swift tests passed, including 240 authenticated chunk replies
  spanning both passes, wrong order, wrong size, changed data, incomplete
  capture and invalid device binding.
- The compiled production GATT callback served the same 240 ordered slices
  across all nine manufacturer blocks under ASan/UBSan; block sizes came from
  the manufacturer structs, including the 2,048-byte input block.
- Full Swift suite passed: 73 Core tests, one owner-local skip, and one Apple
  test. The signed-local Mac `.app` passed `codesign --verify --strict`; the
  unsigned arm64 iPhone `.app` built against the iPhoneOS SDK and passed its
  plist/binary checks. Neither app was installed on a physical device.
- No physical BLE pairing, transfer-duration, export-sheet or manufacturer
  coexistence result is claimed. The first live test requires a separately
  authorized secure-service firmware installation and a private export check.

The observed Change Grip/Order issue remains a separate, uninstalled E14
candidate. This app change does not alter radio reconnect or LED behavior.
