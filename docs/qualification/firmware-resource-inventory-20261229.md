# GCU-R4K firmware resource inventory

**Current source checkpoint, 2026-12-30:** the full-option Leviathan
`1798534807` rehearsal linked at 496,796 B application FLASH and 139,752 B
primary RAM in two independent builds with matching BIN/UF2 digests. This is
328 B FLASH and 4 B linked RAM beyond the prior 4806 rehearsal. The installed
controller remains `1798534805 / 0xB005`. Dynamic heap/stack, radio queues,
CPU busy time, LED current and end-to-end input latency are still unmeasured;
the link numbers are not substitutes. See [exact build evidence](integrated-options-20261230.md).

**4810 wake-source stack gate:**
[`check_target_stack.py`](../../tests/gcu-qualification/native-wake/check_target_stack.py)
recompiles the exact
isolated 4810 `ns2_poweron_wake.c` and `wake_radio.c` sources with their
recorded Cortex-M0+ `-O3` compile commands and `-fstack-usage`. Required frames
are 224 B for `cb_hoja_poweron_wake`, 168 B for
`radio_probe_ns2_wake`, 80 B for `hci_command` and 64 B for `exchange`.
The sum of all frames reported in those two files is 704 B, below the 1,024 B
local-source gate. The gate rejects a changed isolated source or disabled wake
build flag. It does not measure whole-core stack high-water, nested library
frames, dynamic allocation or physical battery-start behavior.

**2026-12-30 integrated-options rehearsal:** The full optional-source
configuration now links at 491,164 B application FLASH and 137,644 B primary
static/reserved RAM, with two independent BIN/UF2 hashes matching. See the
[exact flags, hashes and gates](integrated-options-20261230.md). This does not
replace runtime stack/heap, CPU or physical timing measurements.
Including the existing Grip trace/visual diagnostic also links twice with
matching hashes at 494,812 B FLASH and 139,740 B primary RAM. These are
source images only and do not replace installed build 1798534805.
With the V4 Switch button macro extension, the same traced full-option link
uses 495,116 B FLASH and 139,740 B primary RAM in two reproducible builds;
see [V4 evidence](switch-macro-v4.md). Runtime headroom is still unknown.
Adding on-controller D-pad recording uses 495,244 B FLASH with unchanged
linked RAM in two further reproducible builds.
Mapping-aware programming save uses 495,428 B FLASH and the same linked RAM
in two further reproducible builds; see [V4 evidence](switch-macro-v4.md).

**2026-12-30 source-build update:** The normal, uninstalled source build now
links 434,036 B flash and 131,100 B static RAM. The opt-in programming,
turbo, single-face macro and Switch-only remap build links 450,924 B flash
and 131,804 B static RAM (SHA-256
`cded98e2fdcedaed1c66955a10bc5274e003aac4b9bfd47b8cb7a3a48e76ab21`).
This is a 16,888 B flash and 704 B static RAM increment under identical
build settings. Runtime stack/heap and report latency remain unmeasured.
The actual installed pair is `1798534805 / 0xB005`; neither source image was
flashed. The table below preserves the earlier 2026-12-29 B5-v2 snapshot.

This is a source and linker audit of the **uninstalled**, opt-in GCU 1 build
made after the B5 v2 macro increment (`GCU_FACE_SEQUENCE=ON`). It is not a
measurement of the installed `1798534803 / 0xB005` pair. The source tree's
full integrated options have separate earlier [build evidence](integrated-source-rehearsal.md).

| Resource | Observed evidence | Limit / remaining measurement |
| --- | --- | --- |
| RP2040 application flash | Linker: 440,196 / 978,944 bytes (44.97%); 538,748 bytes unused in this image | This build is not the all-option release image |
| RP2040 primary SRAM | Linker: 131,428 / 262,144 bytes (50.14%); 130,716 bytes unallocated by static link | Not a peak runtime free-memory value |
| Main `.data` / `.bss` / `.heap` | ELF section table: 14,032 / 115,044 / 2,048 bytes; separate RP2040 scratch stack reservations 2,048 bytes per core | Per-core stack high-water and heap peak not instrumented |
| Largest named static allocations | `s_pool` 11,840 B, audio PCM sine table 8,192 B, boot update buffer 8,192 B, gamepad state 6,040 B; HCI `_txq` and `_rxq` are 4,096 B each | Symbol sizes from `arm-none-eabi-nm -S`; size is not usage |
| RP2040/ESP32 HCI bridge | Two 4,096 B RP2040 queues, 8 unacknowledged 32 B frames, max 1,100 B packet in `hlink.h` | Actual high-water, retry distribution and saturation need runtime capture |
| USB | TinyUSB config: two HID, two CDC, two vendor interfaces; endpoint 0 and HID/vendor buffers are 64 B, task queue 128 entries | Exact active descriptor differs by controller mode; USB poll timing is not inferred from buffer sizes |
| Private persistent records | IDs 0–10 in `record_hal.h`; optional B5 v2 keeps the existing 36-byte profile record shape and four slots | Migration and physical power-loss proof remain; never relocate pairing record IDs |
| ESP32 installed bridge | Preserved local `0xB005` application image is 457,776 B, SHA-256 `cc60e2b51cb346a74ec716528953878718b190a28862e9ad157172919550e790` | Image file length is not mapped flash/IRAM/DRAM use. The exact installed bridge ELF/map and runtime heap/stack counters are not available in this workspace |
| CPU and processing latency | Historical RP2040 button-scan instruction fixture reported 210 modeled cycles for 4,096 patterns; RGB host selection fixture reported 310 ns median per 32-group frame | Neither is whole-board CPU utilization or physical button-to-console latency. Per-core busy/idle and worst-case ISR/service timing require instrumentation |

An additional [production mapper host benchmark](mapped-input-host-benchmark.md)
compares the default mapped-input path with turbo and V4 macro code enabled
under the same synthetic inputs. Its coarse Apple M2 medians were 42 ns and
83 ns respectively, with the automation profile disabled. This is host
processing evidence only; it does not replace the target CPU or latency gate.

The current build has ample *link-time* flash and static RAM room for bounded
new features, but the safety budget is not yet established from dynamic use.
Before enabling a new integrated image, obtain stack high-water on both cores,
allocator peak, queue high-water and missed-report counts under paired
gameplay, RGB, configuration and update stress. Instrumentation must be
bounded and disabled in the normal release path. Retain the current static
link limits as hard build gates and compare all-option images against the
earlier 475,780 B flash / 137,356 B SRAM rehearsal, not this smaller build.

No duplicate production subsystem was removed in this audit. The existing
mapped input pipeline, profile record store, RGB rule engine, WebUSB command
handler and Bluetooth bridge are the reuse points for the new requirements.
Removing them for nominal headroom would create mode and recovery risk.

### Historical output path consolidation finding

`mapper_get_input()` already applies mapping, turbo and the optional face
sequence in that order. The current reactive animation calls
`mapper_get_translated_input()`, which precedes those automation passes and
therefore cannot satisfy output-reactive lighting. `core_switch.c` constructs
the final Switch report through `ns_api_generate_inputreport`; USB reports
are accepted at `usb_hal.c`'s `hhl_tusb_report_send`, and wireless reports use
the FLOSS HID send path. The correct future producer is a small, nonblocking
accepted-report transition event at those transport boundaries, consumed by
the existing RGB task. Calling the mapper again from RGB would generate a
different turbo/macro phase and add input work. An unchanged repeated report
must produce no new press event. Multi-mode report layouts and hardware LED
group mapping remain to be qualified before enabling this path.

The optional accepted-report producer and RGB consumer have since been
implemented and host-qualified; see
[output-reactive RGB](output-reactive-rgb-offline.md). The preceding paragraph
records the original design finding, not the current implementation status.
