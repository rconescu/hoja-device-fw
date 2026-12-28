# Closed-case pair installer backend: source qualification

The unified installer's backend now sends the working application's USB
commands for RP2040 BOOTSEL and ESP32 ALTFLASH. Its read-only preflight checks
the same Mac port, double-reads the private 64 KiB through BOOTSEL, returns to
normal USB, probes ESP32 ROM through onboard CH340, then requires a normal
return by external Power button. It contains no hidden-button prompt.

For an RP2040-only transition, it enters the existing HOJA USB updater,
double-reads the bootloader and private top area, compares the latter with the
fresh ROM backup, and validates the exact target UF2/BIN plus reviewed
bootloader compatibility before processor consent. After consent, its write
uses the production HOJA application-slot protocol, verifies the bootloader
and private area are unchanged, reboots, and checks the target pair. A failure
before an application write returns to the source application; a partial
write remains in update mode for a reviewed resume procedure.

**Execution is still disabled.** The generic RP2040 prewrite path now creates
an owner-only receipt after consent and before the first application sector.
The receipt binds source and target pairs, the reviewed manifest and app
hashes, the same Mac USB port, and the protected bootloader and private-area
hashes. A write rechecks it. This receipt and its tamper tests do not yet
constitute an owner-operable generic resume flow; the packaged resume command
and interrupted-write fault qualification remain open. A radio-changing pair
is also blocked before consent because the old and new processors may not communicate
in the intermediate combination. The source-only radio probe does not resolve
that mixed-pair recovery risk. No physical write or end-to-end pair transition
was performed for this backend.

The affected release-preflight suite passed 148 tests with one existing skip,
including five private-receipt integrity tests and the consent ordering test.
The existing six closed-case HOJA updater emulation tests and five closed-case
radio tests passed. The `esp-auto-rom.py` file is an emulator command-line
tool requiring its fixture arguments, not an automatically discoverable test.
The exact owner package and its checksum are recorded below after rebuild.

The exact 49-file owner package was rebuilt from tool commit `eaf57fc`.
Its `SHA256SUMS` SHA-256 is
`32bd036ef775c7048adad157c5a9736efb2e0198e26b004407d552dd3e698e41`.
Every file verified, both plan-only launchers passed, the package rejected
`Installer.command --execute` before USB access, and the exact packaged
interrupted-restore simulation passed. The installed controller was not
flashed or rebooted for this source-only change.

The next 50-file owner package was rebuilt from tool commit `ff1d410` with
the private resume-receipt module. Its `SHA256SUMS` SHA-256 is
`e3ff0ffd19f4da67fcd8b6bd69d2acf2ee77e51ee7a9e58ab58c5316b3ca83fd`.
All 50 files verified; RP2040-only and two-processor plans remained
read-only, `Installer.command --execute` still rejected before USB access,
and the exact packaged interrupted private-restore simulation passed.
The controller was not accessed or flashed for this rebuild.
