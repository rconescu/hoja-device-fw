# Closed-case private-backup binding and Switch 2 observations, 2026-12-29

The controller was identified over normal USB as `GCU 1` before and after the
read-only binding. The installed pair remained RP2040 `1798360006` and ESP32
`0xB005`. All nine configuration blocks matched the owner-only capture.

The exact owner package's `PrivateClosedCaseRestore.command --bind` entered the
RP2040 ROM through the running USB interface, read the entire private 64 KiB
region twice, matched it to the preserved owner-only backup, read the flash ID
using a RAM-only helper, and wrote a device-binding receipt only beside that
local backup. It then rebooted to normal USB and checked both versions and all
nine configuration blocks. No controller flash or settings write occurred.
The receipt and private bytes remain outside the public repository.

Two earlier non-writing binding attempts stopped safely before creating the
receipt. The first provided insufficient picotool error detail; the second
identified a `picotool save` argument-order error on macOS. The tool now uses
the pinned picotool argument order and redacts device details from errors.
The exact package was rebuilt after the correction. Its 55 file checksums
verified (`SHA256SUMS` SHA-256
`706aef58a23f61b45ed15eb9808cc65f4a61b9362d090b32f541dc5cd6818fee`)
and the release-preflight suite passed 205 tests. The corrected
physical binding then passed with normal firmware return.

The owner tested the installed pair on Switch 2 without a firmware update.
After console sleep and GCU shutdown, the first A + Power start showed the
expected yellow wake indication and restored menu control. The second cycle
showed white blinking without yellow and did not wake the console. Starting
the console with its Power button then allowed the still-blinking GCU to
reconnect and control the menu. This is a repeat-wake failure, not evidence
that the gameplay pairing was lost. On Change Grip/Order, the GCU stayed on
and immediately reclaimed player 1. These are owner observations; no radio
trace of the console event was captured.

After separate owner authorization, the exact package's `--trial` selected an
older record sector with a current copy and two other older copies. It changed
one unused tail byte, read the changed sector back, restored its exact original
4 KiB, and verified the whole 64 KiB against the owner backup. The tool then
returned the controller to normal USB and rechecked RP2040 `1798360006`,
ESP32 `0xB005`, and all nine settings blocks. The Mac independently saw `GCU 1`
afterward. No firmware image was installed, and the private capture was not
published.

This physically qualifies a bounded private-sector restore from a booting
application's software ROM path. It does not exercise interrupted power or
prove independent recovery from a nonbooting RP2040. Keep that limitation
explicit in FW-01 and the `hosts-v1` installation decision.
