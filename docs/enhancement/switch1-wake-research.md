# Switch 1 wake: isolated firmware work

The isolated Classic-capability decoder's bit positions were cross-checked
against the [Bluetooth Core HCI supported-command table](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core_v6.3/out/en/host-controller-interface/host-controller-interface-functional-specification.html)
and the [Core 5.1 extended feature page-2 table](https://e2e.ti.com/cfs-file/__key/communityserver-discussions-components-files/538/Core_5F00_v5.1.pdf).
One-hot tests now check each of the six command bits and four page-2 feature
bits independently, so swapped labels cannot pass via an all-bits fixture.
The current-source SRAM probe later ran on the installed `0xB005` bridge and
reported the listed standard Classic commands and features; see the
[2026-12-28 physical receipt](../qualification/closed-case-physical-20261228.md).
Those bits cannot establish the private packet timing and controller handoff
needed for Switch 1 wake. Earlier preparation notes below describe the
sequence before that physical result.

The [public protocol analysis](https://github.com/608/NS1-Wakeup-Demo/blob/main/docs/wakeup-protocol.en.md) describes a three-stage BR/EDR exchange before normal paging. The controller sends a target-address-derived wake access code, receives the console's address, logical transport address and clock, sends its own address, then initiates an ACL link with the response timing. The current `0xB005` GCU bridge exposes HCI command/ACL/event packets over HLINK, initializes the stock ESP32 BTDM controller and relays them through VHCI. It exposes no control operation for the required raw access code, unwhitened packets or subslot receive timestamp. A new ESP32-side implementation and bounded HLINK command would be required; an RP2040 HCI-only change is insufficient.

The [ESP32 demonstration](https://github.com/608/NS1-Wakeup-Demo/blob/main/README.en.md) reports success on ESP32 chip revision 3 and ESP-IDF 5.5.0, but explicitly relies on controller ROM/shared-memory access and warns that other revisions may differ. The GCU's physical ROM read identified an ESP32-PICO-V3-02 revision 3.1. The demonstration is a feasibility lead, not proof that its internal addresses or scheduling work on this unit. Its source is CC BY-NC 4.0, so no implementation code from it is incorporated into the enhancement or proposed upstream product work.

The isolated [`wake_packets.c`](../../tests/gcu-qualification/ns1-wake/wake_packets.c) prepares the public BR/EDR sync and wake words and checks the 17-byte response against the explicitly selected host address before producing a Phase 3 identity payload. Published example vectors, invalid lengths, wrong host, reserved address and ASan/UBSan checks pass. This module has no radio operation, is not linked into either installed firmware or the current enhancement target, and does not establish Switch 1 wake.

Remaining offline work is to investigate controller-side CSB and clock hooks in the exact ESP-IDF/ROM revision, prepare a recoverable ESP32 diagnostic for live controller state, and define an authenticated, bounded bridge transaction with a fail-closed return to HCI gameplay. The existing bridge has no live-state query, and the straightforward pure-RAM ESP-IDF BTDM diagnostic does not fit; a different RAM bootstrap or a separately authorized diagnostic application is needed. Physical qualification must then establish actual RF transmission/reception, timing, battery cost, wake acceptance, and rollback on the GCU. Keep the existing Switch 2 path isolated until this evidence exists. Host classification must be explicit; a Classic pairing key alone does not say whether the peer is Switch 1 or Switch 2.

An isolated SRAM-only HCI feature probe is now implemented behind `GCU_STANDBY_HCI_CLASSIC_FEATURES=ON`. It reads Local Supported Commands (`0x1002`), Local Supported Features (`0x1003`) and page-zero Local Extended Features (`0x1004`) through the existing `0xB005` HLINK bridge, after the diagnostic's volatile radio start/reset. It does not send wake packets or initiate a connection. The target built with the pinned Pico SDK and the existing USB trace/radio/HCI options; its UF2 is at `.git/qualification/ns1-classic-features/gcu-r4k-standby.uf2`, SHA-256 `19dc1c7d875715c3c06f4c6c2974e7775613a459d96febd4dcbd6ed4a63c3bff`, SRAM span `0x20000000..0x2000C200`. It has **not** been loaded into the controller. A supported-commands bit would not prove the private controller schedule and raw-packet hooks used by the demonstration.

The next source-only revision decodes [Bluetooth Core HCI](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core_v6.3/out/en/host-controller-interface/host-controller-interface-functional-specification.html) command octets 30–31 for Truncated Page, Connectionless Peripheral Broadcast and synchronization-train support, then queries Extended Features page 2 only when the controller advertises it. It reports the page-2 broadcast master/slave bits separately from command support. The strict parser rejects incomplete or wrong-page responses and passed ASan/UBSan tests. A fresh SRAM-only target built at `.git/qualification/ns1-classic-caps/gcu-r4k-standby.uf2`, SHA-256 `3515f188f284e331ba2dfc0a94c3f55f684648a8f934fc106be95387598c6414`, with UF2 SRAM span `0x20000000..0x2000C400`. It has **not** run on the GCU. Even positive standard HCI bits would not prove that this controller revision exposes the private timing/raw-packet operations used by the demonstration. The [ESP32 datasheet](https://www.espressif.com/sites/default/files/documentation/esp32_datasheet_en.pdf) lists connectionless broadcast in hardware; the [ESP-IDF architecture guide](https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-guides/bt-architecture/overview.html) separates host HCI access from controller/link-control internals. Hardware capability, stack exposure and Switch acceptance are distinct questions.

The public demo checkout inspected for this update was commit `b3f9b7f`. It uses ESP32 controller ROM/shared-memory mechanisms beyond HCI and is licensed CC BY-NC 4.0. No source from it was copied into the firmware or proposed upstream work. Its separate Switch 2 capture procedure depends on recording a wake packet from a paired reference controller; that is not evidence of own-identity native pairing and is not part of this Switch 1 diagnostic.

The exact HHL `0xB005` bridge source was rechecked at commit `e2e9f03fe4edaf882eceaa3e4e05a7398c9f348e`. Its control dispatcher handles hello, radio start and battery monitoring; HCI command, ACL and SCO packets are passed to the stock VHCI controller. It has no CSB RX descriptor, controller-clock or ROM-link handoff interface. In contrast, the demonstration's phase-2 receiver reads controller RX descriptors directly because ordinary HCI event delivery is too late for its phase-3 timing. Its ACL handoff accesses controller `lm_env`, `hci_env` and `lc_env` state and ROM functions. Standard HCI supported-command bits therefore cannot establish end-to-end Switch 1 wake on `0xB005`.

The installed bridge's serial console does not supply a hidden live-state
query: `stats` prints HLINK, I2C and VHCI queue counters, and other lines are
forwarded to the RP2040 console. Its HLINK control dispatcher accepts only
HELLO, START_RADIO and BATMON; HCI channels pass standard packets to VHCI.
Thus a Mac serial or RP2040 SRAM client can inspect those published counters
and HCI feature pages but cannot read initialized CSB descriptors, controller
clock timing or the private function table from `0xB005`. The isolated
flash-resident `ns1state` variant remains uninstalled. This is a current
firmware-interface boundary, not evidence that the ESP32 radio lacks the
required capability.

The first isolated radio boundary is now met: the SRAM HCI capability probe read this unit's Classic command and feature pages without a flash write. The next boundary is an original diagnostic for the exact ESP32 revision that checks shared-memory layout, controller clock and CSB descriptor access **without sending a wake packet**. A generic ESP-IDF application may execute from flash, so a RAM-only ESP32 diagnostic requires separate loader and memory-map proof before it can be called non-writing. Any eventual wake transaction must have an explicit selected Switch 1 host, a strict time limit, a clean HCI handback and an application-independent restoration route. No part of this establishes physical RF timing, console acceptance or post-wake gameplay yet.

The closed-shell SRAM launcher had a stale pair gate: it accepted only RP2040 `1798035900` with radio `0xB005` even though the protected installed RP2040 is `1798120004`. Its exact-pair preflight now accepts both verified RP2040 versions with `0xB005` and still rejects other combinations before any ROM transition. A focused offline test covers both accepted pairs and mismatched versions. The isolated classic-capability UF2 remains SHA-256 `3515f188f284e331ba2dfc0a94c3f55f684648a8f934fc106be95387598c6414`; the corrected launcher has **not** loaded it on hardware. Its software BOOTSEL entry is application-dependent, while RP2040 BOOTSEL ROM itself is application-independent. The launcher verifies SRAM span, exact USB topology, before/after firmware identity and private calibration blocks; any actual run still needs owner coordination so a failure can be recovered safely.

The non-writing launcher now also admits the exact protected installed
`1798360006 / 0xB005` pair; the focused gate test rejects adjacent and
mismatched versions. A fresh SRAM-only Classic capability image built from
the current sources at `.git/qualification/ns1-classic-caps/gcu-r4k-standby.uf2`
with SHA-256 `b665675bb7a996061aecb0b04dcf919e43a033562f4c905f3f5c6967cbf22138`.
Its UF2 targets SRAM `0x20000000..0x2000C500` (end exclusive). The compiled
Classic parser passed ASan/UBSan, the launcher pair-gate test passed, and the
current source still routes the cable-only command 10 to the RP2040 ROM.
The image was built and checked offline before the 2026-12-28 physical run.
The previously documented image hash above describes an older local artifact
and is not interchangeable with this current image.

The current `b665675b...` SRAM image was then loaded without a flash write
on 2026-12-28. The installed `0xB005` controller accepted HCI Reset and
reported the strict Classic command and extended-feature bits for truncated
page, CSB TX/RX and synchronization train/scan. The probe disabled the radio,
returned to `1798360006 / 0xB005`, and a read-only follow-up verified all nine
settings blocks. Exact results are in the [physical receipt](../qualification/closed-case-physical-20261228.md).
This removes the standard HCI feature-query uncertainty, but the raw access
code, subslot receive timestamp, private controller layout and ACL handoff
remain unimplemented and unverified. It is not Switch 1 wake qualification.

### Standard HCI commands after the physical capability read

The advertised Truncated Page and Connectionless Peripheral Broadcast bits
are useful controller evidence, but they do not provide a complete
host-command-only wake route. The [Bluetooth HCI specification](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/host-controller-interface/host-controller-interface-functional-specification.html)
defines Truncated Page as an ordinary address-targeted page that ends on an
ID response. Its broadcast-data command supplies data only after a broadcast
LT_ADDR is reserved. Neither command gives the host arbitrary BR/EDR packet
access codes, unwhitened DH3/DH5 framing, or a controller-side timestamped
response and transmit slot. The [published Switch 1 wake analysis](https://github.com/608/NS1-Wakeup-Demo/blob/main/docs/wakeup-protocol.en.md)
instead describes raw unwhitened Phase 1 packets, a Phase 2 response, and a
Phase 3 packet about 634 microseconds later. Thus a successful HCI command
status would not establish that the required wake waveform was emitted or
that the handoff can occur. Do not spend a physical session treating a
standard Truncated Page or broadcast-data probe alone as wake qualification.
This is an interface limitation of the current HCI-only approach, **not** a
proof of ESP32 radio incompatibility. Continue with the isolated ESP32-side
controller-state/backend investigation before any wake transmission attempt.

The exact physically tested UF2 is also preserved outside Git metadata at
`GCU-R4K-Local/GCU-R4K-NS1-Classic-Caps/gcu-r4k-classic-caps-sram.uf2`, with
an owner-local SHA-256 manifest and plain-language README. Its copied hash
and SRAM address span were checked against the original diagnostic artifact.

The original, read-only [`gcu-ns1-rom-fingerprint.py`](../../scripts/gcu-ns1-rom-fingerprint.py) is a second prepared experiment. [Espressif's ESP32 ROM map](https://github.com/espressif/esp-idf/blob/v5.5.7/components/esp_rom/esp32/ld/esp32.rom.ld) publishes CSB receive and transmit entry points; [Espressif's serial protocol](https://docs.espressif.com/projects/esptool/en/latest/esp32/advanced-topics/serial-protocol.html) permits `READ_REG` through the ROM bootloader with the RAM stub disabled. The tool pins and verifies the owner-local recovery kit, checks flash identity, reads four words at each of four published ROM code addresses, and prints only SHA-256 digests. It never calls those entry points or reads pairing memory. Five offline parser/command/preflight tests pass and the exact 2,480-file owner recovery kit verified locally. The same four code fingerprints were read on the GCU on 2026-12-28 through the closed-case physical R shoulder + Plus route, then matched both pinned Espressif ESP32 rev0 and rev300 ROM ELFs; see the [physical receipt](../qualification/closed-case-physical-20261228.md). This establishes only the code words at those addresses, not controller shared-memory layout, correct scheduling, Switch wake or gameplay handoff. The entry route remains application-dependent.

An isolated [hybrid stack link experiment](switch1-hybrid-stack.md) now establishes that the pinned ESP32 bridge can compile with Bluedroid available under ESP-IDF 5.5.7 and fit inside its app partition with host lifecycle code retained. It does not link the public demonstration into the GCU firmware or establish runtime host handoff or RF wake. A non-flashing source script repeats the build and records its size and local image hash; deterministic binary output is not claimed. The installed `0xB005` remains unchanged.

A separate [controller-only wake design](switch1-controller-only.md) now distinguishes the demonstration's Bluedroid pairing/gameplay code from the raw baseband wake requirement. A source-only admission and handoff policy passes ASan/UBSan, including exact-host selection, bounded attempt, host-change cancellation and fail-closed VHCI return. No ESP32 backend or RF function has been implemented or installed.

The pinned ESP-IDF 5.5.7 also offers `CONFIG_APP_BUILD_TYPE_RAM` and
`CONFIG_APP_BUILD_TYPE_PURE_RAM_APP`, which can produce an `esptool --no-stub
load_ram` image. An isolated build of the **full** HCI bridge with the
controller-state probe and both options reached the linker, but its IRAM
segment exceeded `iram0_0_seg` by 200,080 bytes. Pure-RAM mode also removed
flash functions that the bridge still references (`esp_flash_read/write`,
`esp_flash_erase_region`, `spi_flash_mmap/munmap`). The first configuration
attempt stalled because the pinned Bluetooth CMake file expanded an unset
`idf_target` to a filesystem-root glob; setting `-Didf_target=esp32` let the
build reach the linker. The failed link log and staged inputs are retained
locally in `.git/qualification/ns1-ram-probe-attempt-20261228/` without a
controller write. This rules out loading the existing full bridge image as
an unchanged RAM-only diagnostic; it does **not** rule out a smaller,
purpose-built RAM probe or Switch 1 wake on the installed hardware. Any RAM
probe still needs a checked image memory map and a closed-case ROM return
procedure before a physical run.

A separate [minimal pure-RAM controller probe](../../tests/gcu-qualification/ns1-wake/minimal-ram-probe/README.md)
removed the bridge, I2C, battery monitoring and HLINK entirely. It still
could not link after adding only stock BTDM controller initialization and
three read-only controller-state pointer checks: `.iram0.text` required
`0x47a32` bytes in the ESP32's `0x20000`-byte IRAM region, overflowing by
168,844 bytes. Its source and the failed-link receipt are preserved; no
ESP32 image was created or run. Thus simply trimming the existing ESP-IDF
bridge is not a viable RAM-only initialized-controller probe. An alternate
controller bootstrap or a separately authorized, recoverable flash-resident
diagnostic would be a different engineering path, not a proven hardware
limitation on Switch 1 wake.

The same minimal probe was then built with the pinned IDF's BR/EDR-only
controller mode, removing BLE while retaining the Classic path needed for
Switch 1. That pure-RAM link also failed: IRAM overflow was 125,948 bytes,
42,896 fewer than BTDM but still far beyond a small logging trim. Its
failed-link map attributes 85,657 bytes to the controller archive and 36,568
to PHY inside the declared 250,530-byte IRAM text section. The tracked
Classic-only configuration, ignored receipt, log and compressed map make the
comparison reproducible. No ESP32 image was produced or installed. A custom
ROM-assisted bootstrap or a separately authorized flash diagnostic remains
unresolved; this result does not establish radio hardware incompatibility.

The source-tree `gcu-closed-shell-radio.py fingerprint` action now combines
the already checked software ALTFLASH entry with the read-only ROM code
fingerprint tool. It verifies the owner package, requires an operator to be
present, binds the CH340 device to the original Mac USB port, queries the ROM
without a flash write, and guides a Power-button return to normal USB. Only
four SHA-256 digests leave the fingerprint helper. The affected radio,
fingerprint and packager tests pass; the owner-local package has not been
rebuilt from this source yet. The ROM fingerprint was subsequently taken from
this unit and matched the corresponding words in both pinned Espressif ROM
ELFs. This narrows the revision-specific code question but does not prove
shared-memory layout, RF timing or Switch 1 wake.

The owner-local `GCU-R4K-Enhancement-Installed-Hotfix-1798360005` installer
was refreshed from committed source after adding the fingerprint action and
external ZR + Plus read-only entry option. Its 54-file SHA-256 manifest passed,
and both packaged `plan` paths verified the exact B005 image and recovery kit
without contacting the controller. The original ALTFLASH path can enter the
ESP32 ROM through a booting application's USB command; the button chord is a
separate application-dependent path. Neither had yielded this unit's ROM
code fingerprints at the time of packaging. The later closed-case physical
probe obtained them and returned to normal mode without writing flash.
