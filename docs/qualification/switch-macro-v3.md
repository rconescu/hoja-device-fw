# Switch-only single-button macro assignment (source-only V3)

Status: implemented in optional source, offline qualification in progress.
The installed `1798534805 / 0xB005` pair has not changed. This does not
implement on-controller macro recording or authorize a firmware installation.

V1/V2 records retain their two-face trigger. The V3 record reuses the same
36-byte, four-profile, atomic ID 10 store and marks a **single** face trigger
with `reserved == 3`. It keeps the eight-step, two-second, Switch-only output
limits and excludes HOME, Power, Plus, Minus, Capture and analog trigger travel.
Profile zero remains automation-free. A V1/V2 read or write cannot silently
interpret a V3 profile; it receives an invalid status instead. A future record
version remains disabled without rewriting it.

The Mac app and the owner-private sequence helper probe V3 by reading the
disabled profile. They fall back to V2 or V1 on an explicit invalid response.
The Mac editor offers one-button assignment only after a V3 read, exports a
version-bound private backup before mutation, sends one guarded write and
requires matching readbacks. The standalone recovery kit is unchanged; its
original firmware and independent ROM paths remain authoritative.

Offline evidence: face-sequence C state/runtime/host-failure tests; virtual
record-store restart test; Python backup/restore tests; Mac core codec,
stateful USB, bridge-gate and client lifecycle tests; RP2040 target build with
V3, turbo and development-only programming gestures. The target linker reports
446,420 flash bytes and 131,676 RAM bytes with these three options enabled.
These are link-time allocations, not runtime high-water or latency data.

Outstanding: on-controller recording and assignment flow, its RGB feedback,
physical HHL coexistence and Switch 2 gameplay verification. V3 remains an
optional uninstalled extension. No physical save or console test was run.
