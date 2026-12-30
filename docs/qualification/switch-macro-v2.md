# Optional Switch macro v2 checkpoint

The optional B5 configuration handler now accepts protocol version 2. Version
1 remains byte compatible and face-only. Version 2 uses the existing record
space to encode up to eight steps and two seconds of Switch output: A/B/X/Y,
four D-pad directions, L/R and digital ZL/ZR. HOME, Plus, Minus and Capture
cannot be synthesized. Opposing D-pad directions and malformed masks fail
validation. The two-face trigger chord is required and profile 1 remains
unautomated. The extended sequence runs only in Switch mode. A mapped manual
button, analog trigger or system input cancels it without suppressing that
physical input. Report-mode transitions and disconnects rearm it on release.

The output bit layout is compact, while the firmware's mapped input enum has
an analog ZL slot between digital ZL and ZR. The target implementation maps
output bit 11 explicitly to digital ZR. A regression test checks that the
analog ZL slot remains unchanged. The runtime also restores the same mapped
slots if a configuration generation changes during a report.

The Mac editor advertises extended outputs only after a B5 v2 read succeeds.
Older firmware returns an invalid-version reply and the reader falls back to
v1. Native USB writes use the separate bounded gate, fresh private exports,
one write and durable readback. The `.gcsq` backup records its protocol
version; restore probes the device and rejects a version mismatch. Existing
v1 backups remain readable. A v2 record must be exported or cleared before
downgrading to firmware that only understands v1; a downgrade must preserve
private flash and cannot be called a macro-compatible rollback without that
step.

## Offline qualification

- Production C face-sequence, runtime record and host-failure tests: 3/3 pass.
- The same three host cases pass again under AddressSanitizer and
  UndefinedBehaviorSanitizer after the digital ZR slot correction.
- Mac core, guarded USB bridge and stateful client workflow tests: pass.
- Source backup/restore version-bound tests: 4/4 pass.
- Opt-in GCU 1 target build: pass; flash 440196 / 978944 bytes, static RAM
  131428 / 262144 bytes. These linker numbers do not include peak stack or
  dynamic allocation.
- Signed Mac bundle: see the corresponding build receipt in the roadmap.

No B5 v2 image was installed. The physical editor, HHL coexistence, output
timing, power and input latency remain acceptance gates. The installed
`1798534803 / 0xB005` pair remains unchanged.
