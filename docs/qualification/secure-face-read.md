# GCU-07 read-only authenticated face-sequence inspection

The debug Mac/iPhone secure-service probe can optionally read all four face-sequence profiles through the restricted WebUSB route. It requests them in order, validates each production-format response after the secure frame's nonce and sequence checks, then reads the set a second time. Only two matching complete sets produce a local checked `.gcsq` export bound to the firmware pair authenticated during the same session. The probe sends no settings write. An invalid, reordered, missing or changed reply fails without export.

The two focused Swift tests cover ordering, malformed replies and the checked backup round trip. The complete Swift suite passed 69 Core tests (one owner-local package-plan skip) and one Apple test. The Mac release and unsigned iPhone app targets built. The optional secure service is not present in the installed firmware. Live CoreBluetooth delivery, secure enrollment and exported-file behavior still need a separately authorized candidate and physical qualification. The archive holds sequence settings and firmware versions, not pairing secrets.

The app also disables the normal configuration scanner while the secure diagnostic is active, keeping the two app clients from opening competing sessions. This is a UI guard; live radio coexistence still requires physical qualification.

The shared Swift core now has a preparatory face-sequence edit admission gate.
It requires the exported device-bound `.hjb2` to match a fresh two-pass read
and the exported `.gcsq` to match all four live sequence records before
constructing the existing one-shot editor. Focused tests cover the accepted
edit, wrong device, changed live values, incomplete reads, corrupt backup and
firmware mismatch. The gate is not wired to the Bluetooth UI and does not
send a settings write. The 78-test Core suite passed with one owner-local
skip; no installed controller or app was changed.
