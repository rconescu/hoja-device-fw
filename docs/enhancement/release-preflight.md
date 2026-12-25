# Unified firmware-pair preflight foundation

The source verifier [`gcu-release-preflight.py`](../../scripts/gcu-release-preflight.py) is read-only. It validates a versioned compatibility manifest for the GCU-R4K, exact RP2040 UF2 span and SHA-256, all three ESP32 flash segments and offsets, the 2,480-file standalone recovery kit, the private calibration archive and all nine active private configuration blocks. An optional `--device-readonly PAIR_NAME` checks the attached controller's two version reports and reads those nine blocks twice. No install command exists in this foundation.

The working compatibility manifest is owner-local at `GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json` and is ignored by Git. It names the exact installed `1798120004 / 0xB005` pair and original `1752900969 / 0xA02C` pair. Its private backup references and contents stay outside public repositories. From the project root, run:

```sh
python3 scripts/gcu-release-preflight.py \
  --package-root GCU-R4K-Local \
  --manifest GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json
```

For physical read-only version/configuration checks, use the recovery kit's bundled Python and append `--device-readonly installed-1798120004-b005`. This requires the controller in normal USB mode on the Mac; it does not enter a bootloader.

The complete future installer must add a compatibility-aware state machine, a fresh owner-only backup before the first write, explicit per-processor owner authorization, the qualified ESP32 ROM and RP2040 BOOTSEL transitions, post-write readbacks, and deterministic recovery instructions at every interrupted stage. It must refuse an enhancement pair until its exact image hashes, source revisions and recovery route have been added to the manifest and qualified. Offline checksum verification is an integrity check, not a cryptographic proof of who produced an image.

The host test suite checks path traversal, symlinks, digest mismatch, incompatible identity, wrong flash offsets, oversized segments and UF2 span rejection. It also verifies that a modified recovery verifier cannot execute before its own SHA-256 is checked against the already verified recovery manifest. Exact-package offline verification passed for both listed pairs and the local backups. The physical `--device-readonly` option remains unrun at this checkpoint.
