# Private RP2040 top-area restoration (experimental)

The owner package's read-only `PrivateTopCompare.command BEFORE AFTER` launcher
verifies its own checksums, then runs `gcu-host-record-inspect.py` on the two
private dumps. The comparison accepts
private 48 KiB record-pool dumps or complete 64 KiB top-area dumps. It reports
only IDs whose newest CRC-valid payload changed or disappeared, never their
contents. A new optional record is allowed. With two complete 64 KiB dumps it
also reports whether the final four private sectors are byte-identical; with
48 KiB inputs that result is unknown. Keep both input dumps outside public
repositories. The comparison and its synthetic fault
tests do not qualify physical restoration or open the `hosts-v1` install gate.

The separate owner-local enhancement package includes `PrivateTopBindIdentity.command`, `PrivateTopRestoreExperimental.command`, a pinned Apple Silicon `picotool`, its libusb dependency and licenses, plus the source-only restore sequence. These tools are **not** invoked by the ordinary installer. The restore tool can restore a 64 KiB private RP2040 top-flash backup after an owner-authorized firmware transition, including inactive HHL profiles and other private records. It does not restore ESP32 flash or replace the original firmware images. The exact GCU-R4K ROM write and full restoration have not been physically qualified; keep the `hosts-v1` release gate closed.

## Before any restoration

1. Keep the `GCU-R4K-Recovery` folder and the enhancement package together under `GCU-R4K-Local`. Verify the package's `SHA256SUMS` with `shasum -a 256 -c SHA256SUMS` from inside that package. Keep the 64 KiB backup file private with owner-only permissions (`chmod 600`). Do not place it in a public Git checkout or cloud-shared folder.
2. Identify the exact backup made by the guided installer's BOOTSEL preflight, normally `rp2040-top-64k.bin` inside the fresh private backup directory. Keep its adjacent owner-only `rp2040-top-64k.bin.sha256` file with it. The restore launcher checks that file and the 65,536-byte backup together. For an older backup without the sidecar, calculate its SHA-256 with `shasum -a 256 /path/to/rp2040-top-64k.bin` and retain the 64-character result. Never substitute a backup from a different controller or firmware migration.
3. Record the USB bus and port path printed by the installer while the same GCU-R4K was in normal USB mode. Unplug other RP2040 devices. **If the application boots, keep the case closed:** enter immutable RP2040 BOOTSEL through the existing USB `GAMEPAD_CMD_RESET_TO_ROM_BOOTLOADER` command using a reviewed, same-port software workflow, then leave `RPI-RP2` mounted. If macOS does not mount the drive immediately, reconnect the USB cable to the same port without holding any board button. The tool rejects a different ROM device or USB port. Do not copy a UF2 for this top-area step. `PrivateClosedCaseRestore.command` now prepares this software entry and return sequence, but its physical sector restoration remains unqualified and needs separate owner authorization. SW15/SW14 are a last-resort entry only if the controller cannot boot. If it boots but USB does not communicate, stop and diagnose that condition with the shell closed. Software entry is application-dependent and does not qualify the independent fallback.
4. While the private backup still exactly matches the live top area, optionally run `PrivateTopBindIdentity.command --backup /path/to/rp2040-top-64k.bin --bus BUS --ports PORT [PORT ...] --execute-ram-id-probe`. For an older backup without the SHA sidecar, add `--backup-sha256 EXPECTED_SHA256`. The binder verifies the same private top area twice, runs picotool's volatile-RAM flash-ID helper, reads the top area again, and creates an owner-only `.identity.json` beside the backup. It will not overwrite an existing receipt. **This probe is not a pure immutable-ROM read and has not been tried on the GCU-R4K.** Leave the flag off for a write-free command startup check.
5. Run `PrivateTopRestoreExperimental.command --backup /path/to/rp2040-top-64k.bin --bus BUS --ports PORT [PORT ...] --execute-private-restore` from the enhancement package. For an older backup without the SHA sidecar, add `--backup-sha256 EXPECTED_SHA256`. The launcher verifies every bundled file before starting. If an identity receipt exists, the command compares its flash ID to the attached ROM device before planning a write and again before owner consent and sector writes. A mismatched or malformed receipt stops restoration. The command checks the backup and asks you to type `GCU-R4K` to confirm the board, then double-reads the live top area. It asks for a separate exact restoration phrase only if sectors differ. It unmounts the BOOTSEL drive before a write, writes only changed 4 KiB top-area sectors, verifies each and double-reads the full area at the end.
6. If it reports zero changed sectors, no flash write was requested. If any write or verification fails, **leave BOOTSEL available** and keep the private backup; the tool will not retry automatically. After an entirely successful result, exit BOOTSEL, restore the compatible original RP2040 and ESP32 images using the recovery kit if needed, then verify both versions and compare all calibration blocks.

Both launchers' `--help` commands are write-free startup checks. Omitting `--execute-private-restore` or `--execute-ram-id-probe` prevents the respective entry point from opening the ROM backend. Neither utility changes fuses, boot ROM or security settings. The receipt links a matching snapshot to an external flash ID observed at binding time; it is not signed, and a missing receipt leaves the legacy manual restore path available. Do not treat a copied receipt as independent proof of board ownership. A real GCU-R4K RAM-probe exit, read/write trial, exclusive macOS USB access and a full interrupted-write recovery exercise remain required before calling this route owner-qualified.

The restore sequence re-reads all 64 KiB twice after owner consent and rejects
a changed plan before the first write. It also checks each changed sector
against the planned preimage immediately before its write. A mismatch revokes
the remaining write authorization; start a new reviewed plan rather than
retrying the old one. This narrows a stale-plan hazard but does not establish
exclusive USB access or prove that another process cannot race between the
last check and a sector write.

The source restore state machine also passed a synthetic two-host record trial:
an interrupted top-sector write left the virtual pool without a valid host
record; a separately consented retry restored the exact 64 KiB backup, and
the production-format inspector again found both hosts and their manual
selection. The test used fabricated keys and did not print them. It verifies
offline record preservation, not physical ROM writes, ESP32 bonding state or
the owner-local packaged launcher. The `hosts-v1` installation gate remains
closed until physical restoration is qualified.

An optional exact-package test now checks every file listed in the separate
owner-local package's `SHA256SUMS`, loads that package's restore entry point,
sequence and host inspector, and simulates an interrupted sector write followed
by a separately consented retry. The fabricated two-host record is recovered
byte for byte. Run it with
`GCU_INSTALLER_PACKAGE="$PWD/GCU-R4K-Local/GCU-R4K-Enhancement-Guard-75977c0" python3 tests/gcu-qualification/release-preflight/test_packaged_top_restore.py`.
It passed for the 35-file package from source commit `75977c0`. This test uses
a fake ROM backend and does not execute the macOS shell launcher, `picotool`,
USB or physical flash; the physical recovery gate remains closed.
