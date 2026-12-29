# Switch 1 radio ROM boundary

The pinned ESP-IDF controller archive (`libbtdm_app.a`, SHA-256
`ab9fbbdeca32475fc407e4f6dcdeb509a281ea3d7e3cedce4f5e361be2ccd2e2`)
has no DWARF type information. Disassembly of its
`lb_csb_rx_ind_handler` shows reads from its input pointer at byte offsets
4, 6, 8, 12, 16 and 18, and a pointer to data at offset 20. A new static
build check fingerprints those accesses; all seven focused input tests pass,
including rejection of a changed payload offset. This is evidence of an
internal CSB indication reader, not a safe definition of the raw RF receive
descriptor, packet field meanings, allocation bounds or an antenna timestamp.
The existing uninstalled diagnostic image was not rebuilt: its source and
controller behavior are unchanged. The next backend step still requires
revision-specific live, nontransmitting controller-state evidence before any
RF callback or table patch is justified.

The isolated controller-state probe now checks two **live** function-table
entries without calling them or changing the table. In the pinned ESP-IDF
5.5.7 controller archive, disassembly of `config_hci_funcs_reset` stores the
`r_hci_bt_acl_bdaddr_register_hack` relocation at table offset `0x174`, and
`config_lc_funcs_reset` stores `r_lc_start_hack` at `0x2b4`. The probe first
checks that the table pointer and final entry lie in mapped ESP32 DRAM, then
reports only whether each entry matches its linked archive function. It never
logs pointers or pairing material. This is an independent archive cross-check
of the proposed ACL handoff hooks, beyond checking that the symbols link.

The exact probe source passes a host execution test under ASan/UBSan. The test
covers a disabled controller, both matching hooks, each hook missing alone,
unmapped and misaligned tables, a table whose final entry falls outside mapped
memory, and a non-idle CSB receiver. The non-flashing final `controller-probe`
target build at `.git/qualification/ns1-hook-probe-audited-20261227/receipt.json`
passed against the pinned bridge, library and IDF. Its application is 445,792
bytes, leaving 602,784 bytes in the one MiB app partition; local image
SHA-256 is
`9e842f5f5adbc803213c48bcf7601ee956118f762a6f9a247ab2f0e954778a9e`.
The build script itself verifies both store offsets and symbol relocations in
the pinned archive before compiling; its positive and changed-offset tests
pass. The archived image is kept owner-local and excluded from the normal
installation package. The exact image and receipt are also copied outside
hidden Git metadata to `GCU-R4K-Local/GCU-R4K-NS1-Controller-Probe/`, with a
SHA-256 manifest and an explicit no-install instruction. This preservation
does not authorize an ESP32 flash or change the image's unexecuted status.
This is an uninstalled diagnostic variant, not a wake backend or release
image. A live positive match would establish the initialized controller's
hook-table contents, but not the private receive descriptor layout, RF
timestamp accuracy, safe link-state mutation, Switch 1 wake, or gameplay.

The installed `1798120004 / 0xB005` pair was not accessed or changed. This is a static comparison of the pinned local ESP-IDF `v5.5.7` [ESP32 ROM linker map](https://github.com/espressif/esp-idf/blob/v5.5.7/components/esp_rom/esp32/ld/esp32.rom.ld) with the public wake demonstration's described controller requirements. It does not execute ROM functions or establish compatibility with the physical ESP32-PICO-V3-02 revision 3.1.

| Needed operation or state | Published ROM map | Remaining proof |
| --- | --- | --- |
| CSB receive start and stop | `r_ld_csb_rx_start` and `r_ld_csb_rx_stop` have entry points | Correct controller schedule, descriptor layout and receive timestamp on this revision. |
| CSB transmit setup | `r_ld_csb_tx_en` and `r_ld_csb_tx_set_data` have entry points | Raw wake access code and payload emission with the required timing. |
| Controller clock | `r_ld_read_clock` has an entry point | Relation between the reported clock and subslot scheduling at the antenna. |
| ACL handoff | `r_lc_start` and `r_hci_bt_acl_bdaddr_register` have entry points | Correct patched function table, link state offsets, role/state transition and clean return to RP2040 VHCI ownership. |
| Controller data | The map names `ld_csb_rx_env`, `hci_env`, `lc_env` and `lm_env` | These symbols expose addresses, not field layouts, allocation lifetimes or safe mutation rules. |

The existing non-writing ROM fingerprint tool checks four CSB code entry points using the owner-local recovery kit. Its offline parser and kit tests pass. It ran on the GCU on 2026-12-28 through the **closed-case physical R shoulder + Plus route**: the ESP32 ROM answered all four code reads, and normal USB returned with unchanged settings. Each 16-byte fingerprint matched the corresponding segments in both pinned Espressif ESP32 rev0 and rev300 ROM ELFs; see the [physical receipt](../qualification/closed-case-physical-20261228.md) for exact hashes. This establishes those four code words, not revision-specific controller-data layout. ROM mode cannot verify initialized Bluetooth-controller RAM structures or RF timing. The next decisive experiment therefore needs an isolated RAM-resident or otherwise fully recoverable ESP32 diagnostic that starts the controller, checks the specific descriptor/function-table invariants without transmitting, then proves clean restoration of the original bridge. Only after that would a bounded own-identity Switch 1 wake attempt be justified. A missing implementation or mismatch remains a firmware/revision question, **not** proof that the radio hardware cannot wake Switch 1.

The pinned ESP-IDF `v5.5.7` ESP32 controller archive (`components/bt/controller/lib_esp32/esp32/libbtdm_app.a`) also contains `config_ld_csb_tx_funcs_reset`, `r_ld_csb_tx_en_wrapper`, `lb_csb_rx_ind_handler`, `hci_rec_sync_train_cmd_handler` and `r_hci_bt_acl_bdaddr_register_hack`. The isolated controller-policy target's linker map retains all five. This is stronger evidence that the build includes CSB and related link-control code than the ROM map alone, but it says nothing about the private structure layout, which callbacks are safe to replace, raw unwhitened access-code control or RF timing on the unit. The non-flashing link script now asserts these exact linked symbols and records them in its local receipt. It does not call or patch them. A later diagnostic must establish controller initialization, descriptor bounds and timing before any RF experiment; symbol presence is **not** Switch 1 wake support.

An isolated `controller-probe` variant now compiles a read-only initialized-state check into the pinned bridge. On radio start, or when the existing serial console receives `ns1state`, it would report the ESP32 chip revision, whether the BT controller is enabled, whether the CSB RX/TX environment pointers are idle, and whether the controller function-table pointer is aligned and in DRAM. It logs only those booleans and the revision; it does not read pairing records or dereference CSB descriptors, call private ROM functions, patch tables or request RF transmission. The script asserts the two CSB environment cells resolve to `0x3ffb8278` and `0x3ffb827c` in the pinned linker map. It also checks a subtle distinction: this ESP-IDF controller archive defines `r_ip_funcs_p` in application BSS, overriding the same name's ROM-map `PROVIDE` address. A diagnostic that read the ROM-map address as the live pointer would therefore examine the wrong cell in this build.

This variant is an **ESP32 flash application**, not an SRAM-only diagnostic. It has been compiled but never executed on the GCU; no firmware write is authorized by this build. An enabled controller with idle CSB environments and a plausible table pointer would justify further nontransmitting layout/timing investigation, but would still not establish descriptor offsets, raw access-code control, Switch 1 pairing, wake acceptance or gameplay handoff. A failed check would need revision-specific analysis rather than being declared a hardware limitation.

The pinned `controller-probe` compile/link check at `.git/qualification/ns1-controller-probe-20261225-d/receipt.json` passed with a 445,600-byte application image, leaving 602,976 bytes in the 1 MiB app partition. Its local image SHA-256 is `1459e2426af34f7355877c177eb457c52bb0ccf7ea4de79d0a2deccb728971ad`. A subsequent build adds on-demand `ns1state` reporting through the bridge's existing console; its result is recorded separately below. The receipts explicitly mark `hardware_executed` false. These ignored artifacts are not included in the owner installation or recovery packages.

The final on-demand module built at `.git/qualification/ns1-controller-probe-20261225-f/receipt.json`: 445,664 image bytes, 602,912 app-partition bytes free, SHA-256 `2565465c77362a74e3b60cd5639cb4b4ccb2e9a14a275ad7bfada5c9d9467798`. Its exact linker-map checks passed. A preceding staging build of the same size had a different hash; byte reproducibility is not claimed for these experimental ESP-IDF builds. Neither this image nor the earlier ones have run on the controller. All have a normal ESP32 flash-app layout; the source-only link check does not qualify RAM loading or a closed-shell recovery route.

The pinned esptool 4.14.0 `image_info` command now confirms why the exact
445,792-byte probe image cannot simply be sent through `load_ram`: it has a
`0x0eca4`-byte DROM segment at `0x3f400020` and a `0x3e07c`-byte IROM segment
at `0x400d0020`, in addition to its IRAM and DRAM segments. Those two regions
depend on flash mapping. [Espressif's esptool guide](https://docs.espressif.com/projects/esptool/en/release-v4/esp32/esptool/advanced-commands.html)
states that `load_ram` executes a RAM-loaded image but SPI-flash-mapped
segments do not load correctly. [ESP-IDF's ESP32 memory guide](https://docs.espressif.com/projects/esp-idf/en/v5.0/esp32/api-guides/memory-types.html)
describes the IRAM, DRAM and flash-mapped regions. This is a limitation of
**that build layout**, not proof that a smaller purpose-built RAM diagnostic
or a recoverable ESP32 flash diagnostic is impossible. No `load_ram` command
was sent to the controller.

After tightening input provenance, the same nontransmitting variant rebuilt at `.git/qualification/ns1-controller-probe-input-gate-20261225/receipt.json`. The clean ESP-IDF commit, clean HOJA library commit, staged probe-source SHA-256 and five linked symbols were recorded. The image is again 445,664 bytes with 602,912 app-partition bytes free; its SHA-256 is `497e8f91f0ed2187324b5dc8ec8e9d2e5e57b2e2daacda566c1edf589b6558fc`. The different hash remains a staging-path reproducibility limit. The input-gate tests pass 3/3, and no USB or controller operation occurred.
