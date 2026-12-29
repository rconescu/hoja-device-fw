# Switch 1 wake-only controller path

## Repeated-cycle policy boundary

The isolated wake policy now has an explicit rearm step after a clean bridge
return. The caller must establish that gameplay has released the radio; only
then does the policy erase the prior host response, timing and identity and
return to idle. Active or failed handoffs cannot rearm. An ASan/UBSan host
test completes two consecutive wake-policy cycles and checks stale timing is
not reused. Eight pinned-link input tests pass, including a check that the
linker symbol test cannot count a discarded section. The policy's rearm
function is retained at an executable address in an uninstalled ESP32
controller-only build. Its 445,616-byte app image leaves 602,960 bytes in the
one MiB partition; local SHA-256
`38aff34eb4d274b99eb69e072a38b8d95763d56a85b2488f9ed59e2044976ec9`.
The ignored build receipt is
`.git/qualification/ns1-policy-rearm-linked-20261228/receipt.json`.
This is a source-only lifecycle prerequisite. The build has no raw RF
backend, HLINK wake command or physical Switch 1 result; it is not an
installation image. The `0xB005` bridge and installed controller were not
changed.

The protected installed `1798360006 / 0xB005` pair remains unchanged. This
is an isolated source design and host test, **not** a radio implementation or
a Switch 1 wake result.

The [public Switch 1 protocol description](https://github.com/608/NS1-Wakeup-Demo/blob/main/docs/wakeup-protocol.en.md) requires a raw BR/EDR access code, a timed receive, a controller identity response and an ACL handoff. The pinned demonstration uses Bluedroid GAP/HID for its own bonding and gameplay as well as direct ESP32 controller ROM/shared-memory operations for wake. The GCU already delegates Classic pairing and gameplay to the RP2040 through the `0xB005` VHCI bridge. This leaves a second architectural option: keep the ESP32 controller-only build and add a short, mutually exclusive wake-only baseband phase before restoring VHCI ownership. It might avoid a Bluedroid host and its flash/RAM cost. It still requires the same private controller scheduling, raw receive and ACL handoff capabilities, which have **not** been established on this GCU's ESP32 revision.

[ESP-IDF's VHCI API](https://docs.espressif.com/projects/esp-idf/en/v5.5.7/esp32/api-reference/bluetooth/controller_vhci.html) supports HCI packet exchange and callback registration. That API alone does not expose the required raw packet timing. The alternative Bluedroid-capable bridge link experiment shows that a host stack can fit, but its `143,168` spare application bytes are only a compile/link result. Inspecting the ignored pinned demo build with the pinned Xtensa `size` tool found 13 wake/baseband object files totaling 49,027 bytes of `.text`, 30 bytes `.data` and 14,729 bytes `.bss`. These are **unlinked reference object sizes**, include demo-specific code, omit other dependencies and do not estimate the size of an original GCU implementation. No demonstration source or binary is incorporated into the firmware; its CC BY-NC license is preserved.

The original [`wake_session.c`](../../tests/gcu-qualification/ns1-wake/wake_session.c) is a source-only admission and handoff policy. It requires an explicitly confirmed Switch 1 host, a matching selected bond, a quiescent gameplay radio, a nonzero host-selection epoch, a bounded attempt and the controller's own distinct radio address. A changed host or expired attempt requires radio shutdown. A failed shutdown or bridge restart requires reset rather than sharing a controller between owners. Its host test covers invalid admission, a wrong-host response, Phase 3 identity, timer wrap, host change, timeout and failed handback under ASan/UBSan. It does not touch registers, pair, transmit, connect or prove the radio can execute any step.

The policy now accepts newer repeated Phase 2 responses from the selected host and retains the latest RF receive timestamp and local controller clock. It refuses stale timestamps and a Phase 3 decision more than 634 microseconds after that reception, including across a microsecond-counter wrap. The caller must provide a controller-side RF receive timestamp; a delayed ESP32 task or RP2040 HCI callback timestamp cannot satisfy this contract. The 634-microsecond interval is from the [published protocol analysis](https://github.com/608/NS1-Wakeup-Demo/blob/main/docs/wakeup-protocol.en.md), not a measured timing result on the GCU. The module computes a requested transmit instant but does not schedule RF transmission or establish antenna timing.

The reproducible, non-flashing [bridge build script](../../scripts/gcu-ns1-hybrid-link-check.py) now accepts `--mode controller-only` as well as the existing `host-link` experiment. With the pinned HHL bridge `e2e9f03`, local ESP-IDF `v5.5.7` and library `d7a63f5`, the controller-only image was 445,312 bytes, leaving 603,264 bytes in the pinned 1 MiB app partition. The ignored receipt is `.git/qualification/ns1-controller-repro-01/receipt.json`, with local SHA-256 `ffb9ba52cdef1e6e9a537208a3294aac65e628e8ebae57777829c191f25c4d66`. The corresponding host-link experiment was 905,408 bytes with 143,168 bytes free. These are two **different link configurations**, not memory usage measurements of a working wake implementation. Neither image was flashed, and the controller-only output is not a replacement for the protected installed `0xB005` image.

The new `--mode controller-policy` link check compiles the exact source-only policy and packet module into an isolated ESP32 controller-only target. With bridge `e2e9f03`, ESP-IDF `v5.5.7` and library `1e582d2`, the image is 445,536 bytes, leaving 603,040 bytes in the 1 MiB app partition; its ignored receipt is `.git/qualification/ns1-controller-policy-20261225/receipt.json`, SHA-256 `e6936f3222e2543657e104839607cd346f24fa6553f19b11bff8f6fd4345af7b`. The linker retained a reference to the policy's Phase 3 function and five relevant controller CSB/link-control symbols. The link script now checks and records that symbol set. This is a cross-compile and size check only. It contains no raw-radio backend, HLINK wake command, Switch 1 pairing flow or functioning wake path, and it is not an installation image.

A second ignored build with the symbol assertion at `.git/qualification/ns1-controller-symbols-20261225/receipt.json` passed and again measured 445,536 bytes and 603,040 bytes free. Its SHA-256 is `3d0b8d526a6655606d9b05e91edc10c4238405d1f5d1affc9c1d2cf7df38aa6b`; the differing hash confirms this experimental staging process is not byte reproducible across output paths. No binary from these link checks belongs in a release package.

The unit's four CSB ROM code fingerprints now match both pinned Espressif ROM ELFs after a closed-case read; The installed controller also reported standard Classic broadcast and synchronization-train command and page-two feature bits through a no-flash SRAM probe. Next engineering steps are to identify a supported controller-only mechanism for raw access code transmit, subslot receive timestamp and ACL handoff on the exact ESP32 revision, and implement an isolated bridge command that preserves the GCU's own identity. The backend must demonstrate clean VHCI return on success, timeout and power loss before any deployment candidate can be considered. RF timing, Switch 1 acceptance, gameplay reconnection, current draw and Switch 2 regression require physical qualification. No conclusion of hardware incompatibility follows from the missing backend.

The [ROM boundary audit](switch1-rom-boundary.md) separates officially named controller entry points from the unpublished shared-memory layouts and timing behavior that still need revision-specific evidence.

The pinned `0xB005` bridge also restarts itself if the RP2040 remains quiet for 2,000 ms while the radio is up (`_restart_if_stuck` in `main/main.c`). It registers VHCI immediately after enabling the BTDM controller. An eventual wake-only transaction must therefore keep the interprocessor peer alive or explicitly enter a bounded, mutually exclusive bridge mode before raw controller work; simply blocking the bridge task could trigger a reset mid-exchange. The source-only session policy does not yet alter that watchdog or prove a safe runtime ownership transfer. This is a firmware integration requirement, not a demonstrated radio limitation.
