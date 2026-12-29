# Closed-case recovery checks on installed 1798360006 / 0xB005

On 2026-12-28, the GCU-R4K was connected to the owner's Mac on one USB port.
The shell stayed closed. The installed firmware, pairing, configuration and
calibration were not written. The owner operated only external buttons and
the USB cable during supervised checks.

| Check | Observed result | Qualification limit |
| --- | --- | --- |
| Normal USB preflight | `GCU 1` reported RP2040 `1798360006`, ESP32 `0xB005`; all nine configuration blocks read consistently. The exact owner manifest verified 2,480 recovery files. | Read-only; no restoration. |
| Boot input capture | A first attempted ZL + Plus hold produced 699 Plus samples and no firmware ZL/LB samples. Separate physical L and R shoulder holds produced 674 ZL/LB and 721 ZR/RB samples; no L/R digital-trigger or analog-trigger samples. A clarified physical L shoulder + Plus hold produced 748 reports with both inputs pressed. | Input reports establish the correct physical controls while running, not that the startup scan is always reliable. |
| L shoulder + Plus updater entry | The clarified chord exposed `GCU 1 Update` on the same USB port. The tool double-read the installed bootloader and private top area without an erase or flash write. Its first immediate reboot left the updater enumerated; after the owner confirmed both buttons released, a second software reboot returned `GCU 1`. The corrected probe then waited for explicit release confirmation and passed protected double-read, first software reboot, normal `1798360006 / 0xB005` return and nine-block comparison in one run. | This is an application boot-input path; it cannot rescue an application that never reaches the input scan. |
| R shoulder + Plus ESP32 route | The same-port onboard CH340 appeared. ESP32 ROM answered `flash_id` with no write. The owner used the external Power button and reconnected USB holding A; the tool verified normal RP2040 USB and all nine unchanged blocks. | This is an application boot-chord route, not independent recovery if RP2040 cannot boot. |
| ESP32 ROM code fingerprint | A second R shoulder + Plus session read four public CSB ROM entry points using `read_mem`. All four 16-byte SHA-256 fingerprints matched the corresponding load segments in both pinned Espressif `esp32_rev0_rom.elf` and `esp32_rev300_rom.elf`. The owner returned to normal USB; the tool rechecked RP2040 and all nine blocks. | The matching words establish the code bytes at those four addresses. They do not distinguish those two ROM editions, prove internal controller-data layout or demonstrate RF transmission, Switch 1 wake or gameplay handoff. No pairing record was read. |
| SRAM watchdog expiry | The reviewed 11,776-byte SRAM-only UF2 (`ee11aeafeeb3e9e0a85b9403e286277a7a633d0d0164fc084042a55af71a1444`) entered via software RP2040 BOOTSEL. Its 1.5-second watchdog expired with the HOJA update request set. The installed loader enumerated `GCU 1 Update`; protected bootloader and top-area hashes matched before and after. It rebooted to normal `1798360006 / 0xB005` with all nine blocks unchanged. | Proves this natural watchdog reset path on the installed loader. It does not execute a guard-enabled application, inject a real startup hang, or establish recovery after application code fails before software ROM entry. |
| SRAM Classic HCI feature probe | The reviewed current-source SRAM-only UF2 (`b665675bb7a996061aecb0b04dcf919e43a033562f4c905f3f5c6967cbf22138`, span `0x20000000..0x2000c500`) used the `0xB005` bridge. Fourteen bridge frames passed; controller start and HCI Reset succeeded. Supported Commands `0x1002`, Local Features `0x1003` and Extended Features `0x1004` succeeded. The strict parser reported truncated page, cancel, CSB TX/RX and synchronization train TX/RX commands present, and page-two CSB master/slave and synchronization train/scan bits present. The diagnostic disabled the radio and returned to normal firmware with identical versions and calibration; a follow-up read confirmed all nine settings blocks. | Advertised standard HCI features do not prove private raw access-code control, antenna timing, controller-data layout, Switch 1 wake acceptance or gameplay handoff. This SRAM mode sent no wake packet or pairing request. |

The earlier ZL-named instruction was ambiguous: on this board the firmware's
`INPUT_CODE_LB`/`RB` are the physical **L/R shoulder** buttons, distinct from
the digital and analog trigger inputs. The source probe instructions now name
the physical buttons and allow 60 seconds for a full off/reconnect sequence.
The owner later confirmed that the Power LED was dark before the ZL + Plus
attempt and that both buttons remained held through startup. That attempt
still did not produce a usable updater entry; the subsequent physical L +
Plus route is the verified external-button path.
The L-chord tool also requires a typed release confirmation before it reboots.
The corrected source parse and the affected 4 updater and 7 radio focused
tests passed. The corrected release gate also passed physically. Neither
processor's firmware was flashed during this session.

The four ROM fingerprints were `csb_rx_start`
`665e7484561c9149b80751758ce5e7ef11b6c38eb27ebddfd2f145e86a9a3421`,
`csb_rx_stop`
`4ff5fd2daf8c39d63243fa10027f177dc44b6b8497f2ff0be0c3915e2837db58`,
`csb_tx_enable`
`56e1feba948125ea83100e013d672b82ed9747776f65fa6cf630808b45079598`,
and `csb_tx_set_data`
`f4cfc8a5e412d445a5846fcdb7ed51cf0ea5d18b92b277f355d24907461b854d`.
The reference ESP32 ROM ELF SHA-256 hashes were
`bef39889393de40d7ae8dcf1cfe0bba32435a96a0b6ec35839724a9fddd6049f`
for rev0 and
`920b70635440517866aab2230964a570d2cf2b676658d93c52fbac108c1cca31`
for rev300. The 16-byte comparisons used each ELF's load-segment virtual
address and file contents; no private controller bytes were published.

The Classic HCI probe reported `classic_commands_valid=1`, with
`truncated_page=1`, `cancel=1`, `csb_tx=1`, `csb_rx=1`,
`sync_train_tx=1`, `sync_train_rx=1`. The extended page-two result was
`02025f03000000000000`, with `classic_page2_valid=1` and
`csb_master=1`, `csb_slave=1`, `sync_train_master=1`,
`sync_scan_slave=1`. The diagnostic reported `reason=timeout`,
`radio=0xb005` after its planned 20-second wait and verified normal
application return. It did not modify persistent firmware or configuration.

These checks materially strengthen the closed-case route while the RP2040
application boots. They do not prove that software can run after a nonbooting
application. A changed-sector private top restoration still needs separate
write authorization and physical readback. The optional startup guard remains
default-off and uninstalled. Hidden-button access remains reserved solely for
a controller that cannot boot.
