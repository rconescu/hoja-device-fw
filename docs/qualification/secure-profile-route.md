# Authenticated BLE saved-profile route (source only)

The optional level-4 configuration service now admits the existing `0xB6`
saved-profile snapshot and `0xB7` inactive-profile restore protocol when their
separate board flags are enabled. The installed firmware and legacy HHL GATT
service are unchanged. This closes a source integration gap: the firmware's
guarded profile handlers already existed, but the secure service's WebUSB
allowlist rejected both commands. Library source commit: `d86bd14`.

The allowlist accepts only version 1, four valid profile indices, and the
documented request lengths. `0xB7` additionally requires a nonzero transaction
token and exact BEGIN, CHUNK, COMMIT or CANCEL framing. The production profile
handler still checks inactive target, current CRC, ordered chunks, final CRC,
task handoff and durable readback. The secure channel still requires explicit
mode activation, a durable authenticated level-4 link, a fresh nonce, an
increasing sequence and a separate ACK for each response. An invalid profile
is refused before the sequence advances.

The compiled production GATT callback passed ASan/UBSan admission, refusal,
read-reply, BEGIN, CHUNK and COMMIT reply-routing tests. Fourteen production-handler virtual flash
tests for snapshot and restore passed. Two isolated combined opt-in RP2040
target builds at source epoch `1798435957` produced the same UF2 SHA-256
`accb6e8f59ba4d518efe7720a71c598b98a6d5a8c2f93566fe33d78f9245d449`.
The target used 444,468 B flash and 134,608 B RAM. Build directories were
removed from `/tmp` after hash comparison to avoid retaining 279 MB of
duplicated intermediates. A later [debug native read path](secure-profile-read.md)
uses B6, and an [active-profile preflight](secure-active-profile.md) reuses the
manufacturer's read-only INFO command. The normal Mac/iPhone profile editor
and restore workflow still use the manufacturer-compatible bearer token
service. The secure route remains experimental and has not been installed
or exercised over physical Bluetooth. Profile persistence and official HHL
coexistence on a combined physical candidate remain to be tested.
