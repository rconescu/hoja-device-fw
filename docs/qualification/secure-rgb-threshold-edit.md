# Authenticated RGB threshold edit: offline qualification

The debug Mac/iPhone configuration view can now make one low-battery RGB
threshold edit through the opt-in authenticated BLE service. The installed
`1798360006 / 0xB005` pair has no such service; neither firmware nor an app
was installed on the owner's devices.

The owner must export both the private device-bound `.hjb2` settings backup
and the checked `.gcrb` RGB backup. A new secure session reads all nine
manufacturer blocks and the complete RGB rule set plus threshold twice.
The bytes of the fresh settings backup, the firmware pair, the RGB rules and
the old threshold must match the exports before a SET can be sent. The app
then sends one authenticated `B4` threshold write, checks its exact sequenced
reply and ACK, and reads every RGB rule and the threshold twice again.
Unrelated rules must remain identical and both threshold reads must equal the
target. After an attempted write, a disconnect, timeout or mismatch is an
uncertain outcome. The app does not retry the write automatically and requires
fresh exports for another edit. The normal HHL configuration route remains
available and independent.

Offline evidence:

- The shared Swift transaction test covers identity, current-backup,
  unchanged-value, exact authenticated frame and ACK, and two complete
  readbacks. The full Swift suite passes: 96 Core tests with one optional
  owner-local skip and two Apple tests.
- The compiled production GATT callback accepts a queued `B4` threshold SET,
  holds its result until the settings task replies, and requires the exact
  sequence ACK. Its fixture passes under ASan/UBSan. Existing RGB virtual
  flash tests cover durable threshold behavior separately.
- Both Mac and unsigned arm64 iPhone release bundles build. The editor itself
  is debug-only and is not presented as an installed app feature.

Actual level-4 pairing, ATT negotiation, CoreBluetooth callback order,
power-cycle persistence, HHL coexistence, Switch gameplay and LED current
remain physically unverified. This is an isolated source candidate, not a
release-ready wireless editor or authorization to flash.
