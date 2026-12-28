# Authenticated saved-profile backup in native apps (source only)

The debug secure-service view in the shared Mac/iPhone app can now request all
four durable HHL profile records through `0xB6`. Selecting this read also
requires a fresh authenticated identity read and two complete passes over all
nine manufacturer settings blocks. The existing profile transaction reads each
saved record twice and rejects changed data, CRC errors, missing parts and
out-of-order replies. Its private `.hjpf` archive binds the result to the
firmware pair and device MAC from the verified settings backup. The app offers
an explicit Files export only after the secure result has been acknowledged.
No profile or firmware write is added to this view.

The shared secure frame codec now admits only the firmware's exact B6 request
and B7 BEGIN/CHUNK/COMMIT/CANCEL formats. The app uses B6 for this feature;
B7 is used by the later guarded debug restore client. At this read checkpoint, a Core
test passes 32 synthetic B6 requests through nonce/sequence-bound response
parsing, two-pass profile assembly and device-bound archive validation. It
also rejects a stale sequence. Another test checks valid and malformed B7
framing. The full Swift suite passes 98 Core tests (one owner-local skip) and
two Apple tests. Mac and unsigned iPhone release app builds pass.

The installed `1798360006 / 0xB005` pair does not expose the experimental
secure service or B6. No app or firmware was installed. Live CoreBluetooth
pairing, transfer duration, export UX and manufacturer coexistence require
physical validation on a separately authorized firmware candidate. The
ordinary manufacturer-compatible profile workflow still uses the HHL bearer
token service. A later [debug-only secure restore client](secure-profile-restore-app.md)
adds a separately confirmed write action.

## Secure restore transport check

A separate Core integration test carries the existing inactive-profile B7
transaction through the authenticated frame codec. It covers BEGIN, all
CHUNKs, COMMIT, ACK sequencing, a stale reply rejected before transaction
advance, and two B6 readbacks of the staged record. All 15 secure-frame tests
pass. The replies model firmware behavior; this does not establish a live
Bluetooth restore, flash durability, or the active profile at the time of a
write. The later debug app integration exposes this transaction only after
fresh identity, backup and active-profile checks; see its separate qualification.
