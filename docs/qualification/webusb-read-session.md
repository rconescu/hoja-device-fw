# Configuration read session ownership

The source-only WebUSB handler now holds the request's session across both
fingerprint replies, every manufacturer configuration and static-block chunk,
and the optional saved-profile snapshot reply. The two manufacturer block
serializers retain their original callback API and wire bytes, and add a
context-bearing callback for session-bound reads. Their packet scratch space
is per invocation rather than shared globally. Optional host-metadata and
benchmark replies also use the captured request session. The legacy
whole-settings helper captures one session for its complete read.

The compiled WebUSB fixture forces a transport handoff after the first
fingerprint reply and after the first 32-byte analog-settings chunk. In both
cases the new sink receives no old-session packet. Without this source fix,
the fingerprint test sends the second reply to the new sink and fails its
assertion. A normal two-reply fingerprint read and the manufacturer's legacy
33-packet analog read still pass. AddressSanitizer/UBSan and ThreadSanitizer
both pass the WebUSB fixture. Seven production saved-profile virtual tests
pass. The pinned official HHL application passes 21 operations against the
rebuilt production settings handlers and virtual controller, including
calibration, save and restart persistence.

At `SOURCE_DATE_EPOCH=1798412810`, the ordinary RP2040 target builds at UF2
SHA-256 `b30b1726baa4895f4bdf0c943a70c3fef879d09716bd2512021b2c2485a8b02a`.
The optional secure/host/RGB/automation/snapshot build, with
`GCU_GRIP_SHUTDOWN=OFF`, builds at UF2 SHA-256
`1ac6ed6a94641dd5c314ece4cf4b5900017b7f6d86dcbd1eab8907c219037945`.
These are ignored local build artifacts, not reviewed deployment images.

This does not make sends atomic with transport handoff, revoke an already
queued packet, or qualify live USB/Bluetooth coexistence. Other optional
commands still need individual dispatch and reply review. The installed
`1798360006 / 0xB005` controller was not changed.
