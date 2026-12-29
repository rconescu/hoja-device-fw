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
the bootloader embedded in the installed app build differs. The current
bootloader source therefore cannot be treated as a byte-for-byte description
of installed boot behavior. Physical entry to its updater demonstrates that
the software update request works, but does not demonstrate a bounded
startup-failure fallback.

An app-only startup guard is a possible next offline experiment: arm a
one-shot updater request and watchdog early, then clear the request only
after essential startup and a usable USB/update path. It must preserve normal
shipping, low-battery, wake, wireless and power-off behavior. It cannot
handle a failure before its own first instruction, a corrupt bootloader, or
an installed loader that does not honor the request after a fault reset.
Do not place such a guard in the primary image until isolated target-build,
boot-loop, power-loss, warm-reset and source/installed-loader compatibility
tests pass. A bootloader replacement is a separate high-risk operation and
is not part of the routine app-only path.

## Release gate

For every future flash, verify the exact source pair and local backup,
validated app-only image bounds, preserved bootloader/private sectors,
software updater and ROM entry/return, and a reviewed same-port resume plan.
Reject a write when any precondition fails. Test startup failure and
interrupted transfer on an equivalent board or sufficiently faithful target
emulator before claiming recovery from a valid-looking nonbooting image.
Until then, retain the immutable ROM/hardware recovery kit as a **nonbooting
last resort** and state the residual risk plainly before seeking deployment
authorization. No software-only workflow can guarantee that arbitrary
corrupt or untested code will never require hardware recovery.
