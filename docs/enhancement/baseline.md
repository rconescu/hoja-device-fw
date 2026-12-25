# Protected GCU-R4K baseline

The owner reports that the installed pair, RP2040 `1798120004` and ESP32 `0xB005`, wakes the Switch 2, reports battery state and plays responsively. The RP2040 installation was previously read back on the Mac; this checkpoint has not re-read the live controller. No enhancement build may replace it without separate owner authorization.

The exact RP2040 source used for `1798120004` is tagged `installed-rp2040-1798120004` at device commit `55d43ba`; its HOJA library dependency is `1993ebf`. The ESP32 bridge source is `e2e9f03`. The owner-local `GCU-R4K-Fast-Wake-Experiment` package contains the deployed UF2 and bridge images. Its installer source revision differs from the firmware source revision, as recorded in that package's `source-revisions.txt`.

| Artifact | SHA-256 |
| --- | --- |
| Installed RP2040 UF2 | `ebeaaea5b786ecee15e2716be8bd8d123d44433b9d8e099d487c2edcc687f299` |
| Installed RP2040 BIN | `43217cc3291869ac880263c5f7af6edbee56a2d59fedcf0d4fe3f3459934419f` |
| ESP32 `0xB005` bootloader | `d8186d653259a8186810be0f0f0b10ee223340056b68d8c34bd09da3385bacaa` |
| ESP32 `0xB005` partition table | `7f00b6c042a89b15b0cac534f82ed988caf29278ff5700b0c511eb1b5bb7c820` |
| ESP32 `0xB005` application | `cc60e2b51cb346a74ec716528953878718b190a28862e9ad157172919550e790` |
| Installed-package `SHA256SUMS` | `8634fcb53c08cbbd67616fd141ad0de924e10581b82d9c3a8b0102dfc16954e6` |
| Recovery-kit `SHA256SUMS` | `29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377` |

The packaged `--verify-only` check passed for all 11 candidate files, the UF2 span, the 2,480-file offline recovery kit and the private calibration backup. The recovery kit's own `verify` command also passed. The original RP2040 and ESP32 images remain in that kit. Private calibration, active configuration and pairing records remain outside Git.

The stable development branch is `gcu-v1-switch2`; enhancement work uses `gcu-v1-enhancements` in the device and library forks. The source-only Classic/native host guard committed after the installed image is not part of `1798120004`.
