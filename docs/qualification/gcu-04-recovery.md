# GCU-04 recovery-aware installer qualification

**Status:** offline source and package increment complete; physical ROM restore
and any firmware write remain unqualified. The protected installed
`1798120004 / 0xB005` pair was not accessed or changed.

## Delivered

- The existing manifest verifier, double-read nine-block snapshot, BOOTSEL
  double-read 64 KiB private top-flash backup, pinned ROM tools and independent
  recovery kit were reused. The ordinary installer continues to reject any
  transition to or from a pair declaring `hosts-v1`.
- A failed ESP32 or RP2040 write now reports a possibly partial flash image.
  An invalid target optional-record plan is rejected before backend access.
  World-readable top-area backups fail before write consent.
- The checksummed owner package adds `RecoveryPlan.command` and
  `RECOVERY-PLAN.md`. The command validates both firmware pairs and the recovery
  kit before showing which source images may need a new, independently
  authorized ROM restoration. It has no USB or flash operation.
- A source-extracted flash model exercises interrupted radio and RP2040 writes,
  version failure, source-pair restoration and private top-area sector recovery.
  It is protocol/adapter simulation, not target-binary emulation.

## Evidence

| Check | Result |
| --- | --- |
| Focused release-preflight suite | 83 tests passed, including top-area read/restore faults and complete modeled recovery chain. |
| Recovery source suite under bundled offline Python | 20 tests passed. Default Mac Python lacked pinned `usb` and `serial` modules; this was an environment mismatch. |
| Swift configuration package | 55 tests, one optional owner-local case skipped in the first run. A second five-test installer selection with the exact GCU-04 package passed without skips. Swift executable compiled. |
| Exact owner-local package | `GCU-R4K-Local/GCU-R4K-Enhancement-Qualification-f489a8b`: 33 files passed SHA-256. `SHA256SUMS` digest `75fbd89bf531e186c9d6173b7dcbe6a05d2b5f38e87f8fadfd753a9d63192edb`. Source receipt pins device `f489a8b` and library `c0b6126f7d7c0b13ece9dfd54788c07a98d5d313`. |
| Clean offline process environment | Exact packaged `Installer.command` returned plan only; `RecoveryPlan.command` returned the source image map for partial radio and RP2040 stages with no USB operation. |
| Exact packaged transition code | Fake-flash interruption and recovery chain passed using `GCU_INSTALLER_TOOLS` pointed to the 33-file bundle. |
| Tamper check | Changed packaged planner rejected by `SHA256SUMS` before Python execution. |
| Recovery kit integrity | Existing manifest SHA-256 `29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377`; 2,480 files verified by exact package preflight. |

The new package is ignored owner-local material, not a public release or a new
firmware image. The current protected package was not replaced. Firmware source
and app source are unchanged, so the GCU-03 integrated RP2040 build and HHL
virtual-app evidence remain the applicable target/manufacturer regression
baseline. No new target build or HHL campaign was run against unchanged code.

## Gate that remains closed

The owner's prior read-only ROM observations are historical evidence, not a
physical trial of this exact private top-area restore workflow. Before a future
`hosts-v1` image is installed, the owner must confirm normal USB identity and
both independent ROM entry/exit routes, make a fresh private top-area backup,
and conduct a separately authorized bounded restore/readback trial on the
actual GCU-R4K. The Apple Silicon ROM adapter has no OS-level exclusive USB
lock; that concurrency risk also needs a controlled physical procedure.
Only after the restored 64 KiB image, all nine blocks, calibration and both
firmware versions are verified may the `hosts-v1` transition gate be reviewed.
No simulated result authorizes persistent flash writes.
