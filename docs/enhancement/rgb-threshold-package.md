# RGB threshold offline package qualification

The protected installed pair remains RP2040 `1798120004` and ESP32 `0xB005`. This package does not contain or approve a new enhancement firmware image. It was built locally without controller access from device commit `8dc9b22` and library commit `e8c900e` into the ignored owner-local directory `GCU-R4K-Local/GCU-R4K-Enhancement-Qualification-8dc9b22-v2`. The existing installed/recovery package and private calibration files were not changed.

The new package contains 29 checksummed files. Its `SHA256SUMS` SHA-256 is `d91a09793a3f6f8b6b490e75a6f0e29114485ebc81f14df90a0eacf7ebb8bf9d`. All listed files passed `shasum -a 256 -c`. The exact `RGBSettings.command verify` launcher passed its package checksum gate and decoded a synthetic v2 `.gcrb` archive with a 35% lighting threshold through the bundled offline Python runtime. The exact `Installer.command --help` launcher passed its checksum gate without a device operation. The synthetic archive was deleted after the check.

The source test suite passed 71 release/preflight tests. Five Swift RGB tests, the full 54-test Swift suite (one existing environment-dependent skip), sanitizer-backed RGB host test, Mac release bundle and unsigned arm64 iPhone release bundle passed. Two identical all-option RP2040 builds at `SOURCE_DATE_EPOCH=1798120025` produced UF2 SHA-256 `6065435136c9fdaf82b518948f08d68b891428be72a56e927c65ee88e46e8097`. These builds are ignored qualification artifacts, not an installable release pair.

The v2 threshold command, native editing and backup/restore still require physical configuration-link and LED/current validation after a separately authorized firmware installation. The exact package has no `rgb-v2` source pair in its compatibility manifest, so no RGB-threshold firmware transition is currently offered. Battery protection and shutdown settings were not changed.

## Packaging repair and current package

An in-place refresh of a copied package exposed a read-only bundled libusb file. The packager now leaves already matching utility files untouched and stages a mismatching file beside its destination, verifies its SHA-256, then replaces it atomically. The existing pinned-source and launcher checks were retained, and a new test covers a read-only destination plus repair of a damaged copy. All 72 release/preflight tests pass.

The current ignored owner-local package is `GCU-R4K-Local/GCU-R4K-Enhancement-Qualification-605bef1`, built from device commit `605bef1` and library commit `e8c900e`. Its 29 files pass exact checksum verification; `SHA256SUMS` SHA-256 is `d665d13e9d9b7e43a180e78ada1c99b11f960978a736616ea44103cd026d7983`. Two consecutive package builds produced the same manifest hash. The exact bundled RGB launcher again verified a synthetic 35% v2 archive and the installer opened in read-only help mode. No controller operation was performed. The earlier `8dc9b22-v2` package remains preserved as historical evidence.
