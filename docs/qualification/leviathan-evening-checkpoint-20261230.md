# Leviathan controlled evening checkpoint — 2026-12-30

## Frozen scope and protected hardware

- The last read-only physical version check found RP2040 `1798534805` and
  ESP32 `0xB005`. Neither processor nor any controller setting was written in
  this checkpoint. The installed signed Leviathan Mac app remains `0.2.4`;
  no Mac application build or replacement was made tonight.
- The next firmware image stays RP2040 `1798534810` with unchanged ESP32
  `0xB005`. Its manifest has `FACE_SEQUENCE_V5=false`. Source-only V5 macro
  qualification is preserved without enabling an unqualified record migration.
- The existing owner-local physical candidate and integrated read-only plan
  remain the only current packages. Their installers cannot execute a flash.

## Completed firmware qualification

- Production `mapper_get_input()` now has an opt-in host timing comparison
  with and without the default-disabled turbo/V4 automation checks. The same
  synthetic input stream produced identical nonzero mapped outputs; the
  optimized Apple M2 host medians were 42 and 83 ns. See
  [measurement boundary](mapped-input-host-benchmark.md). This does not
  measure RP2040 processing or input-to-console latency.
- The production V5 player now passes through real report serializers in all
  ten explicit mode layouts. The N64 path also validates analog stick output.
  Eight ASan/UBSan report-serializer executables passed. V5 remains isolated
  from the integrated image; the full mapper/scheduler/transport and private
  recovery gates are open.
- Two new external clean RP2040 builds with the exact 4810 feature profile
  matched the packaged BIN SHA-256
  `a0f719009bf1e0fb6f340a84050bccacbf57ac20378f5f04906e949842dab183`
  and UF2 SHA-256
  `e89edca76a42a67a289039a023ed88cfc0b337a2e87ad5619165493dde7ab82e`.
  The build script's recovery-symbol and link-resource gates passed. The
  application uses 497,988 / 978,944 B FLASH and 137,684 / 262,144 B linked
  primary RAM. Dynamic stack/heap, CPU and ESP32 ELF/map use remain unknown.
  The original ESP32 `0xB005` image is preserved and checksum verified;
  its build source and map are not present in this workspace.
- The exact owner-local release-preflight suite passed 228/228 without skips,
  with both current and legacy recovery packages selected. The pinned official
  HHL app completed its 27-operation production-handler virtual session,
  including calibration, profile, persistence and optional-record retention.
  The production-mapper session regression and an ASan/UBSan mapped-input
  fixture passed. These are simulated/host tests, not a controller boot test.
- Both 4810 package checksum lists passed. The separate recovery kit verified
  2,480 files and its UF2 address ranges. The two packages' RP2040 and ESP32
  images match byte-for-byte. Private backups remain outside public Git.

## Installation decision

**Not ready to install.** The unified execution gate is closed. A complete
private top-area restore and mixed-pair recovery have not been physically
qualified; a checksum or simulated resume cannot prove recovery from a
nonbooting RP2040 app. Repeated Switch 2 wake, wake-to-gameplay and Change
Grip/Order still need a corrected source change and coordinated console
acceptance. No experimental firmware should be installed merely because the
offline build and package checks passed.

## Tomorrow's continuation

1. Resume the existing Goal and read the current roadmap, this checkpoint,
   the exact 4810 package manifest and the installed 4805 diagnostic plan.
2. Finish only independently safe firmware gaps that remain actionable;
   preserve V5 isolation until its combined path and recovery gates close.
   Switch 1 wake stays deferred until other firmware requirements are complete.
3. Arrange one coordinated physical recovery and Switch 2 acceptance session
   when the owner is available. Record exact wake and Grip events before
   changing their policy. Obtain a fresh private backup and qualify recovery
   before any integrated installation.

Owner-local artifacts:

- `GCU-R4K-Local/Leviathan-Physical-Candidate-1798534810-v5ui`
- `GCU-R4K-Local/Leviathan-Integrated-Plan-1798534810-readonly-v5ui-2`
- `GCU-R4K-Local/GCU-R4K-Recovery`

The package `SHA256SUMS` file hashes are respectively
`b134249b6a2f36b3137bdead28de97805c01108cb403487060470ad9475d320d`,
`815be6d03a22d4005eb397b1b47f90476a14bf514733532e311de1d6caa7936b`,
and `29b81dd2bcc5a85b95e450159fb2fdf811dd1e4bc62b04f631d3f8d204046377`.
