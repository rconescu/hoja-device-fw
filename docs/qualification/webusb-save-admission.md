# Manufacturer SAVE_ALL session admission

The production WebUSB dispatcher now passes its admission session into the
manufacturer configuration-command entry point. SAVE_ALL passes that same
ticket to the profile store and its eventual acknowledgement. An expired
ticket is rejected before the save is queued; the legacy no-profile fallback
also rechecks it before committing. The previous direct command and profile
save APIs remain as wrappers for existing callers. HHL's command and reply
bytes do not change.

In the production virtual controller, a same-USB-endpoint reconnect occurs
after the old SAVE_ALL ticket is captured. That stale command produces zero
record writes after 25 settings ticks. A fresh WebUSB SAVE_ALL then writes
the changed settings and returns the expected acknowledgement. A negative
control that recaptures the new session after handoff writes the changed
settings, demonstrating why the admission ticket must be retained. Both profile
session tests pass. The compiled WebUSB fixture passes AddressSanitizer/UBSan
and ThreadSanitizer; the pinned official HHL application passes 21 virtual
operations, including save, backup restore and persistence through restart.

At `SOURCE_DATE_EPOCH=1798412810`, ordinary and optional RP2040 target builds
pass with UF2 SHA-256 values
`6a2751e64cb074793c5b6289cad64caea30a4f934b953fdcfcbc83e56d776a02`
and `85e56e6923ea89f61b630995475091153dc4ce16955a8cd4d6a5b20efa730923`.
The optional build keeps Change Grip/Order shutdown disabled. These are local
qualification images, not installation packages.

This rejects a command already stale at the checks; it does not make a
profile write atomic with a later transport handoff. Manufacturer block writes
and other configuration-command callbacks still need individual ownership
qualification. The installed `1798360006 / 0xB005` pair was not changed.
