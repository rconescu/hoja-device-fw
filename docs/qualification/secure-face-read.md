# GCU-07 read-only authenticated face-sequence inspection

The debug Mac/iPhone secure-service probe can optionally read all four face-sequence profiles through the restricted WebUSB route. It requests them in order, validates each production-format response after the secure frame's nonce and sequence checks, then reads the set a second time. Only two matching complete sets produce a local checked `.gcsq` export bound to the firmware pair authenticated during the same session. An ordinary read-only scan sends no settings write. An invalid, reordered, missing or changed reply fails without export.

The initial read-only qualification covered ordering, malformed replies and the checked backup round trip. The Mac release and unsigned iPhone app targets built. The optional secure service is not present in the installed firmware. Live CoreBluetooth delivery, secure enrollment and exported-file behavior still need a separately authorized candidate and physical qualification. The archive holds sequence settings and firmware versions, not pairing secrets.

The app also disables the normal configuration scanner while the secure diagnostic is active, keeping the two app clients from opening competing sessions. This is a UI guard; live radio coexistence still requires physical qualification.

The debug-only Mac/iPhone view now uses the shared admission gate for a
one-shot authenticated face-sequence edit. It requires exported private
`.hjb2` and `.gcsq` files, starts a fresh secure scan, verifies all nine
settings blocks and four face profiles twice, and sends one B5 SET only when
both exports match the live controller. It checks the authenticated result
and ACK, then reads every face profile twice again. The edited profile must
equal the target; the other three must remain unchanged. Any failure after
dispatch reports an uncertain outcome without retry. The secure write frame
is 54 bytes, so the app checks the negotiated CoreBluetooth write limit
before dispatch; the same check covers the 22-byte turbo edit.

Offline evidence: 78 Core tests (one owner-local skip), two Apple tests, and
the production GATT callback B5 SET/ACK fixture under ASan/UBSan pass. The
debug app compiles, and both release app bundles build. This is an
experimental source path, not a qualified
physical feature. Actual ATT negotiation, CoreBluetooth callback ordering,
durable settings, ordinary HHL coexistence and Switch gameplay remain to be
tested on a separately authorized firmware candidate. The protected
installed pair was not modified.
