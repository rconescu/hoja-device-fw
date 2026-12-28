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

**Execution is still disabled.** A generic private resume receipt and exact
packaged resume flow are not yet implemented. A radio-changing pair is also
blocked before consent because the old and new processors may not communicate
in the intermediate combination. The source-only radio probe does not resolve
that mixed-pair recovery risk. No physical write or end-to-end pair transition
was performed for this backend.

The affected release-preflight suite passed 142 tests with one existing skip.
The existing six closed-case HOJA updater emulation tests and five closed-case
radio tests passed. The `esp-auto-rom.py` file is an emulator command-line
tool requiring its fixture arguments, not an automatically discoverable test.
The exact owner package and its checksum are recorded below after rebuild.
