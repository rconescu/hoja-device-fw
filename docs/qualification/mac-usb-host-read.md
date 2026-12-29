# Native Mac USB saved-console read and selection

The optional production B1 host command already returns public routing
metadata and a host address, never the Classic pairing key. The native USB
bridge now admits only exact B1 read requests for the header, four possible
slots and capture status. The Mac page uses the existing two-pass host reader
and shows only confirmed generation, wake policy, profile and priority. It
does not display or export host addresses. A separate exact B2 gate permits
one manual or automatic next-connection selection only; it cannot change a
pairing key, confirmed console generation, wake strategy or profile. The Mac
requires an exported private settings backup, rechecks firmware, all settings
and the complete host list, then sends one address-guarded selection. Durable
ACK, two header/row readbacks, a full two-pass host read and final settings
comparison are required. Lost ACK or changed state stops without retry.
Classification, wake and profile edits remain in authenticated configuration.

Qualification on 2026-12-29: three focused core tests pass for a stable list,
a changed second pass, corrupt USB padding and unsupported firmware. The
read-only USB gate tests pass. The new selection case covers fresh preflight,
address guard, durable success, stale host rejection and lost ACK uncertainty.
The Mac-client unsupported-firmware case fails closed with no settings write.
The complete Swift suite passed: Mac 27 tests
(5 opt-in physical cases skipped), Core 201 (1 owner package case skipped),
Apple 6, with no failures. `build-mac-app.sh` produced a signed release bundle
and verified its signature. The existing B1 production handler was unchanged
and its prior virtual qualification was reused.

The installed RP2040 diagnostic 1798534803 lacks B1/B2, so a live Mac host
read/selection and GUI review need a compatible authorized firmware later.
No physical firmware or settings write was performed.
