# RP2040 application-only image gate

`scripts/gcu-uf2-app.py` validates a complete RP2040 UF2 against its exact
BIN before extracting the application bytes for a future closed-case pair
installer. It rejects gaps, reordered blocks, another chip family, writes
crossing the staging boundary, mismatched BIN data and nonzero UF2 padding.
The release preflight now accepts all-or-none `app_binary`,
`installed_bootloader_sha256` and
`reviewed_embedded_bootloader_sha256` fields on an RP2040 pair. When supplied,
package verification checks the BIN hash, UF2/BIN correspondence, embedded
bootloader hash and application bounds. The later prewrite gate also compares
the attached bootloader against the reviewed installed hash. A pair without
these fields remains usable for historical planning but is rejected by the
closed-case application prewrite gate.
The existing HOJA updater remains the only intended RP2040 write backend for
a booting controller; the validator performs no USB or flash operation.

The installed HOJA bootloader hash is
`ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48`.
Both physically installed application-only targets, `1798360005` and
`1798360006`, embed bootloader hash
`4a0cdb7fb5b0957255ba3cd46b65d9f6d1094698bbd01245c5f9e55ebed98847`
in their build UF2 files. The app-only updater preserved the installed
bootloader, and these applications ran on it. Consequently, a generic
byte-for-byte embedded-bootloader equality rule would reject known working
images. A target with different embedded boot bytes requires an explicitly
reviewed, pinned hash; that hash alone does **not** prove application/bootloader
ABI compatibility for an untested release.

The seven focused validator tests, including both exact owner-local target
images, their pinned UF2/BIN SHA-256 values and a full manifest gate for
`1798360005`, passed. The existing six
closed-case HOJA updater emulation tests passed. Future release packaging
still needs to include the new fields for its target pair and integrate this
gate with private backup, per-processor consent,
app-only write/readback and physical acceptance. No firmware was flashed for
this qualification.

The exact owner-local installer package was rebuilt from tool commit `68649c2`
with the validator bundled. It contains 49 checksummed files; `SHA256SUMS`
SHA-256 is
`dfd580c5d7d309dacca1dd9602e5fef05b198e227fc1d0c23aedacaafc818575`.
Every package checksum, the plan-only ROM command, the plan-only pair
transition and the packaged interrupted-restore simulation passed. The
current historical compatibility manifest does not contain a new reviewed
target pair, so this package cannot execute a new integrated installation.
