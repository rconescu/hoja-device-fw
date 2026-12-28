# RP2040 application-only image gate

`scripts/gcu-uf2-app.py` validates a complete RP2040 UF2 against its exact
BIN before extracting the application bytes for a future closed-case pair
installer. It rejects gaps, reordered blocks, another chip family, writes
crossing the staging boundary, mismatched BIN data and nonzero UF2 padding.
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

The six focused validator tests, including both exact owner-local target
images and their pinned UF2/BIN SHA-256 values, passed. The existing six
closed-case HOJA updater emulation tests passed. Future release packaging
still needs to bind an exact BIN and reviewed bootloader compatibility to its
manifest, then integrate this gate with private backup, per-processor consent,
app-only write/readback and physical acceptance. No firmware was flashed for
this qualification.
