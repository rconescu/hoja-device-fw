# WebUSB command admission across transport handoff

The dispatcher now passes its captured session to the manufacturer profile
handler and the default-off saved-profile, host-control, RGB, turbo and
face-sequence command handlers. Their existing direct APIs remain wrappers
for local callers; the session-aware entry points reject an expired ticket
before reading or queueing a command. This closes the gap where dispatch
accepted an old connection but the handler captured a newer one after a
handoff. It does not change any command format or enable an optional feature.

A compiled WebUSB fault hook changes the sink after admission and before
profile dispatch. The current handler rejects the stale command; a current
command succeeds. Replaying the prior dispatcher with the same hook fails the
new negative-control assertion because it invokes the legacy profile route.
Production RGB, turbo, face-sequence and host-control handlers each reject a
stale explicit session without a reply or queued write. Their nine CTest
cases pass under both AddressSanitizer/UBSan and ThreadSanitizer. The compiled WebUSB fixture passes
both AddressSanitizer/UBSan and ThreadSanitizer. Fourteen production profile
snapshot/restore virtual cases pass, and the pinned official HHL app passes
21 operations through the rebuilt virtual controller.

At `SOURCE_DATE_EPOCH=1798412810`, the ordinary RP2040 source builds at UF2
SHA-256 `2e00d524c500f9aa8048e41e638be60addfd38027180e7217ae11ac4b5cf3d4c`
(432,804 B application FLASH, 131,100 B RAM). The optional secure/host/RGB/
automation/profile build, with Change Grip/Order shutdown disabled, builds at
UF2 SHA-256 `b520161030271d2d5771f05d7eceaa6474d17c1bcea6f5de14b68c9ef92641a0`
(465,732 B application FLASH, 137,136 B RAM). These are local source
qualification images, not deployment packages.

Manufacturer block writes and some manufacturer command callbacks still need
their own admission and response-context review. This work does not make a
send atomic with a radio handoff, establish live Apple Bluetooth behavior or
qualify the Switch 2 Change Grip/Order signal. The installed `1798360006 /
0xB005` controller remains untouched.
