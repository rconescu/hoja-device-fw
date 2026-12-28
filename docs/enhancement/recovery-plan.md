# GCU-R4K interrupted update: offline recovery map

This guide travels with the checksummed owner-local installer. The adjoining
`GCU-R4K-Recovery` folder contains the original firmware images, offline Mac
runtime and independent ROM recovery menu. Keep the fresh private configuration
folder and its `rp2040-top-64k.bin` file; neither belongs in a public repository.

After a stopped guided update, read the stage in `Installation stopped:`. From
the enhancement package, request a **non-writing** pair-specific map:

```sh
./RecoveryPlan.command --from-pair SOURCE --to-pair TARGET --stopped-stage STAGE
```

The launcher verifies the installer checksum list, the exact firmware images,
the 2,480-file recovery kit and the private calibration/configuration references
before it prints a plan. `esp32_may_need_restore` and
`rp2040_may_need_restore` name processors whose writes may have started.
An interrupted processor is treated as damaged even if some bytes were written.
The plan does not access USB, resume flashing or roll back automatically.

1. If the failure was before a processor write, exit the ROM/helper mode and
   read both running versions. Do not assume the app is healthy from USB alone.
2. If an ESP32 write was attempted and the RP2040 still boots, use its
   closed-case ALTFLASH/CH340 command to probe ESP32 ROM. Restore all three
   **source** ESP32 segments only after owner approval and a fresh ROM probe.
3. If an RP2040 write was attempted and the application still boots, use its
   closed-case updater or software command to enter immutable BOOTSEL ROM and
   restore the **source** image after owner approval. If both processors are
   listed, restore the radio first, then the RP2040. The kit's button-driven
   `Recover.command` is a last resort only when the controller cannot boot.
4. Return to normal mode. Require the source RP2040 and ESP32 versions and all
   nine configuration blocks to match the fresh private backup. Compare stick,
   trigger and IMU calibration. Do not use or retry a mixed or unverified pair.
5. If settings or pairing records differ, preserve the private top-area image.
   `PrivateTopRestorePlan.command` can compare it without writing. The separate
   experimental restore route requires fresh consent and a physically qualified
   ROM write; it is not part of automatic rollback.

The top-area backup includes the full 64 KiB RP2040 private flash region. The
historical installer double-reads it through BOOTSEL before either processor
write, but its hidden-button execution route is disabled. A future closed-case
installer must retain that private backup gate. A fresh restore pass double-
reads the live region and changes only different sectors; after interruption,
a new pass and new consent are needed.
The `hosts-v1` install gate remains closed until physical top-area read/write
and post-restore verification are proven on this GCU-R4K. If the application
boots, all ROM/update entry must use the closed-case software routes; do not
open the shell for a routine preflight or restoration. SW14/SW15/SW16 access
is reserved for a controller that cannot boot. Software entry
alone does not prove recovery from a nonbooting image, and no package checksum
or emulator test substitutes for that independent fallback.
