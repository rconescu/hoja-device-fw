# GCU-07 read-only authenticated turbo inspection

The debug Mac/iPhone secure-service probe optionally reads the production
turbo settings packet through the existing restricted WebUSB route. It
requires two matching authenticated, nonce-and-sequence-bound replies before
it prepares a private `.gctb` backup using the firmware pair read during the
same session. The app offers a local file export and sends no settings write.
The response is checked by the existing four-profile `HojaTurboSnapshot`
decoder, including the automation-free profile 0 rule. A changed second
snapshot fails without offering a backup.

The Swift codec test exercises the secure packet, stale-sequence refusal,
turbo decoding and checked backup round trip. The complete Swift suite passed
67 Core tests (one owner-local package-plan skip) and one Apple test; the Mac
release and unsigned iPhone app bundles built. No installed firmware exposes
this optional service. CoreBluetooth delivery, authenticated enrollment,
manufacturer coexistence and the exported file workflow remain physical
checks after a separately authorized installation. The backup contains
settings and firmware versions but no pairing keys.
