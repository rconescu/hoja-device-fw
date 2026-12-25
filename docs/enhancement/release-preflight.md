# Unified firmware-pair preflight foundation

The source verifier [`gcu-release-preflight.py`](../../scripts/gcu-release-preflight.py) is read-only. It validates a versioned compatibility manifest for the GCU-R4K, exact RP2040 UF2 span and SHA-256, all three ESP32 flash segments and offsets, the 2,480-file standalone recovery kit, the private calibration archive and all nine active private configuration blocks. An optional `--device-readonly PAIR_NAME` checks the attached controller's two version reports and reads those nine blocks twice. No install command exists in this foundation.

The working compatibility manifest is owner-local at `GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json` and is ignored by Git. It names the exact installed `1798120004 / 0xB005` pair and original `1752900969 / 0xA02C` pair. Its private backup references and contents stay outside public repositories. From the project root, run:

```sh
python3 scripts/gcu-release-preflight.py \
  --package-root GCU-R4K-Local \
  --manifest GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json
```

For physical read-only version/configuration checks, use the recovery kit's bundled Python and append `--device-readonly installed-1798120004-b005`. This requires the controller in normal USB mode on the Mac; it does not enter a bootloader.

[`gcu-config-snapshot.py`](../../scripts/gcu-config-snapshot.py) prepares a fresh private pre-install backup from the same read-only WebUSB path. It verifies the exact package first, requires the selected source firmware pair, reads all nine blocks twice, writes owner-only files to a new Mac directory and verifies every file digest. It sends no controller write or save command. It rejects a destination inside the public checkout unless it is under the ignored owner-local package. For example:

```sh
python3 scripts/gcu-config-snapshot.py \
  --package-root GCU-R4K-Local \
  --manifest GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json \
  --source-pair installed-1798120004-b005 \
  --output 'GCU-R4K-Local/Private Preinstall Snapshot'
```

The script has not yet been run against the physical controller. The existing kit's stock metadata layout differs from the bridge layout; the read-only preflight now uses the correct product identity and radio-version offset for either pinned pair. Host tests exercise both layouts without USB hardware.

The read-only [`gcu-release-plan.py`](../../scripts/gcu-release-plan.py) additionally shows a processor-specific ordered transition after verifying the same bundle. For example:

```sh
python3 scripts/gcu-release-plan.py \
  --package-root GCU-R4K-Local \
  --manifest GCU-R4K-Local/GCU-R4K-Enhancement/compatibility.json \
  --from-pair installed-1798120004-b005 \
  --to-pair original-1752900969-a02c
```

It compares exact image hashes, omits unchanged processor writes, and places backup and independent recovery verification before any requested write. Failure recovery is separated under `on_failure` so it is never mistaken for a normal installation step. The result expressly says `automatic_execution_available: false`; its write stages are instructions, not executable flash operations. This planner is not an installation package and makes no assertion about the attached device. The exact local manifest currently lists only the installed and original pairs.

The complete future installer must make this fresh owner-only backup a required gate before the first write, then add a compatibility-aware execution state machine, explicit per-processor owner authorization, the qualified ESP32 ROM and RP2040 BOOTSEL transitions, post-write readbacks, and deterministic recovery instructions at every interrupted stage. It must refuse an enhancement pair until its exact image hashes, source revisions and recovery route have been added to the manifest and qualified. Offline checksum verification is an integrity check, not a cryptographic proof of who produced an image.

The host test suite checks path traversal, symlinks, digest mismatch, incompatible identity, wrong flash offsets, oversized segments and UF2 span rejection. It also verifies that a modified recovery verifier cannot execute before its own SHA-256 is checked against the already verified recovery manifest. Planner tests cover two-processor order, recovery stages, unchanged radio omission, no-write transitions, and unknown pair rejection. Snapshot tests cover private permissions, output location, integrity failure, incomplete blocks, simulated disk interruption and stock/bridge radio metadata. All 16 tests passed and the exact installed-to-original package plan verified offline. The physical `--device-readonly` and snapshot paths remain unrun at this checkpoint.
