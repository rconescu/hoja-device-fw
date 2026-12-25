# Switch 1 radio ROM boundary

The installed `1798120004 / 0xB005` pair was not accessed or changed. This is a static comparison of the pinned local ESP-IDF `v5.5.7` [ESP32 ROM linker map](https://github.com/espressif/esp-idf/blob/v5.5.7/components/esp_rom/esp32/ld/esp32.rom.ld) with the public wake demonstration's described controller requirements. It does not execute ROM functions or establish compatibility with the physical ESP32-PICO-V3-02 revision 3.1.

| Needed operation or state | Published ROM map | Remaining proof |
| --- | --- | --- |
| CSB receive start and stop | `r_ld_csb_rx_start` and `r_ld_csb_rx_stop` have entry points | Correct controller schedule, descriptor layout and receive timestamp on this revision. |
| CSB transmit setup | `r_ld_csb_tx_en` and `r_ld_csb_tx_set_data` have entry points | Raw wake access code and payload emission with the required timing. |
| Controller clock | `r_ld_read_clock` has an entry point | Relation between the reported clock and subslot scheduling at the antenna. |
| ACL handoff | `r_lc_start` and `r_hci_bt_acl_bdaddr_register` have entry points | Correct patched function table, link state offsets, role/state transition and clean return to RP2040 VHCI ownership. |
| Controller data | The map names `ld_csb_rx_env`, `hci_env`, `lc_env` and `lm_env` | These symbols expose addresses, not field layouts, allocation lifetimes or safe mutation rules. |

The existing non-writing ROM fingerprint tool checks four CSB code entry points using the owner-local recovery kit. Its offline parser and kit tests pass, but it has not run on the GCU; it requires ESP32 ROM serial access previously reached with a hidden button. Matching code digests would establish only the code words at those addresses. ROM mode cannot verify initialized Bluetooth-controller RAM structures or RF timing. The next decisive experiment therefore needs an isolated RAM-resident or otherwise fully recoverable ESP32 diagnostic that starts the controller, checks the specific descriptor/function-table invariants without transmitting, then proves clean restoration of the original bridge. Only after that would a bounded own-identity Switch 1 wake attempt be justified. A missing implementation or mismatch remains a firmware/revision question, **not** proof that the radio hardware cannot wake Switch 1.
