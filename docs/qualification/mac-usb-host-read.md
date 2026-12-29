# Native Mac USB saved-console read

The optional production B1 host command already returns public routing
metadata and a host address, never the Classic pairing key. The native USB
bridge now admits only exact B1 read requests for the header, four possible
slots and capture status. The Mac page uses the existing two-pass host reader
and shows only confirmed generation, wake policy, profile and priority. It
does not display or export host addresses. Host editing remains on the
authenticated configuration route.

Qualification on 2026-12-29: two focused core tests pass for a stable list,
a changed second pass, corrupt USB padding and unsupported firmware. The
read-only USB gate tests pass. The Mac-client unsupported-firmware case fails
closed with no settings write. The complete Swift suite passed: Mac 26 tests
(5 opt-in physical cases skipped), Core 200 (1 owner package case skipped),
Apple 6, with no failures. `build-mac-app.sh` produced a signed release bundle
and verified its signature. The existing B1 production handler was unchanged
and its prior virtual qualification was reused.

The installed RP2040 diagnostic 1798534803 lacks B1, so a live Mac host
read and GUI review need a compatible authorized firmware later. No physical
firmware or settings write was performed.
