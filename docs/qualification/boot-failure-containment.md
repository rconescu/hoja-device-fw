# Closed-case boot-failure containment

**Operating rule:** keep a booting GCU-R4K closed. SW14/SW15/SW16 are a
last-resort path only if neither the application nor its USB updater boots.
A failed USB connection, failed radio probe or failed Switch connection does
not meet that condition.

## Routes already exercised on the installed pair

On `1798360006 / 0xB005`, the normal-USB software command entered RP2040
BOOTSEL and returned to the application; the software ALTFLASH command
exposed the onboard CH340 and answered an ESP32 ROM flash-ID probe. The HOJA
application updater also handled a closed-case RP2040 app-only install.
These commands replace routine use of the hidden switches **while the RP2040
application can communicate**. They do not constitute independent recovery
from a nonbooting RP2040 application.
The production settings handlers now also pass a focused virtual-controller
check: a stale session and an unplugged wireless configuration request cannot
invoke either RP2040 recovery entry, while a current wired request reaches
both the HOJA updater and immutable-ROM entry functions. The existing ESP32
ALTFLASH command regression also passes against the same virtual-handler
source. These tests do not observe a physical USB re-enumeration or prove
entry after a broken application startup.

The exact owner package checks firmware identity, image hashes and app-slot
bounds, preserves the installed bootloader and private top area, and verifies
readback. A generic interrupted-write continuation has source and package
simulation, but physical fault injection has not qualified it for arbitrary
future images. Normal unified pair execution remains disabled.

## Remaining nonbooting-image risk

The current HOJA bootloader source checks an application's stack vector,
reset vector and binary-info marker before launching it. Those structural
checks cannot prove that startup reaches USB. The application source enables
a five-second watchdog in `sys_hal_init`, after entering `hoja_init`; a hang
before that call is outside this watchdog. Once enabled, a watchdog restart
can still relaunch the same structurally valid, faulting application.

The installed bootloader SHA-256 is
`ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48`;
the bootloader embedded in the installed app build differs. The exact 32 KiB
installed image is now preserved in the owner-only recovery capture. Running
that captured binary's main dispatch with the
[`installed-bootloader-request.mjs`](../../tests/gcu-qualification/installed-bootloader-request.mjs)
RP2040 instruction test
established six cases: a matching update request and its complement clear both
watchdog scratch words and reach the USB updater, including with an invalid
application; a missing request, bad complement or beacon request takes the
ordinary application path when valid; an invalid application reaches the
updater. The test uses modeled application-validity and USB callees. It does
not emulate a natural watchdog expiry, USB enumeration or the complete
bootloader. The physical software update request has also worked on this
unit. A bounded startup-failure fallback remains unproven.

The [supervised SRAM-only watchdog check](closed-case-physical-20261228.md)
subsequently demonstrated a natural watchdog expiry with the update request
set: this installed loader entered `GCU 1 Update`, then returned to the
unchanged application and settings. This verifies the tested loader path,
not the uninstalled guard-enabled application's startup or arbitrary fault
containment.

An **experimental, default-off app-only startup guard** is now in the source.
`GCU_STARTUP_GUARD=ON` arms the existing HOJA updater request before the
application initializes peripherals and starts its existing five-second
watchdog. The first successful initial `core_init` followed by a completed
task pass clears the request. While it is armed, the scheduler does not feed
the watchdog. A hang or failed initial core setup should therefore reset into
the installed USB updater rather than relaunch the same app indefinitely.
The ordinary reboot path and deliberate ship-mode shutdown clear the pending
request; explicit updater entry and the distinct configuration-beacon request
retain their intended semantics. No bootloader or flash layout is modified.

The source-level request model passes a host C test under AddressSanitizer and
UndefinedBehaviorSanitizer. Both flag-on and flag-off RP2040 target builds
compile with the pinned SDK and existing wake prerequisites. The guarded
build used 440,156 bytes of application FLASH and 132,944 bytes of RAM;
the flag-off build used 439,916 and 132,940 bytes. This is **not target-binary
execution or physical failover evidence**. The guard does not cover faults
before `sys_hal_init`, failure after its first acknowledged pass, a later
transport or mode-switch failure, a corrupt bootloader, or a reset path that
deliberately clears the request. It cannot guarantee USB availability if the
installed loader itself fails. Brownout, low-battery shutdown, warm reset,
watchdog expiry, and installed-loader behavior still need a safe physical or
faithful target-emulated qualification before this flag is enabled in a
deployable image. The installed controller remains on its original, unguarded
`1798360006 / 0xB005` pair. A bootloader replacement is a separate high-risk
operation and is not part of the routine app-only path.

For the isolated builds with `SOURCE_DATE_EPOCH=1798503718`, Switch wake,
reconnect grace and USB enrollment enabled, the guard-on RP2040 BIN SHA-256
was `24e081a70d89165d4928b17cd5aa8190db2ed47098d7842658640962aa7c9edd`;
the guard-off BIN SHA-256 was
`38744a0b73971414c784f54e21293cd82f6987b954de57d2477435fee5648a2f`.
These are development build receipts, **not installation images**. Temporary
build outputs were removed after recording their results.

## Release gate

For every future flash, verify the exact source pair and local backup,
validated app-only image bounds, preserved bootloader/private sectors,
software updater and ROM entry/return, and a reviewed same-port resume plan.
The GCU-R4K build now fails if its linked ELF omits `hoja_init`, `boot_init`,
the HOJA updater and RP2040 ROM entry functions, the software reboot,
the USB configuration-command handler, or USB transport initialization.
The check requires those functions to remain in application flash; a real
diagnostic ELF passed and copies with an omitted entry symbol or all symbols
stripped were rejected. A focused ARM-link test also rejects a missing ROM
entry function and functions linked before the application slot. The exact
diagnostic build reran with this gate and reproduced the earlier UF2 SHA-256
`5b70fd3ff00d9312f642b022b0c26404fc3a97510d9b3e58055ca145c6c105fb`;
its temporary build files were removed after verification. This is a
source/link retention gate only. It cannot
show that a button chord, WebUSB command, ROM transition or return actually
works, and it cannot protect a crash before any entry point runs.
Reject a write when any precondition fails. Test startup failure and
interrupted transfer on an equivalent board or sufficiently faithful target
emulator before claiming recovery from a valid-looking nonbooting image.
Until then, retain the immutable ROM/hardware recovery kit as a **nonbooting
last resort** and state the residual risk plainly before seeking deployment
authorization. No software-only workflow can guarantee that arbitrary
corrupt or untested code will never require hardware recovery.
