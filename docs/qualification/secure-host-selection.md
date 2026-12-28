# Debug authenticated host selection: offline qualification

The debug Mac and iPhone views can now select one saved host or automatic
selection through the opt-in secure BLE service. This is a source-only path;
the installed `1798360006 / 0xB005` pair does not contain the service.
Ordinary HHL configuration and the release app's legacy host editor are
unchanged.

The owner first reads a complete host list twice. The edit starts a new
authenticated scan and checks the fresh firmware pair and all host rows
against that reviewed snapshot. The existing `HojaHostSelectionEdit` then
sends one address-guarded `0xB2` request (or the four-byte automatic request),
requires a successful saved-record acknowledgement and reads the resulting
header twice. For a manual selection it also checks the chosen row's address
on both passes. A changed host, firmware pair, malformed response or failed
readback stops the transaction. After the write is dispatched, timeout or
disconnect is reported as an unknown outcome; the app never retries the
write automatically. The user must read hosts again.

Offline checks:

- The production secure GATT sanitizer fixture passed guarded `0xB2`
  admission, unguarded refusal without sequence consumption and response/ACK
  delivery in [the transport gate](secure-host-control.md).
- `swift test --package-path apps/HojaConfig` passed 84 core tests (one
  owner-local package test skipped) and two Apple tests. The new prewrite
  test rejects changed host addresses and firmware versions; existing edit
  tests cover ACK, two headers, selected-row address and failure cases.
- After the final view/probe changes, the six focused host-control tests
  passed and the debug Mac/iPhone targets compiled. Both release products
  built with `swift build -c release --package-path apps/HojaConfig --product
  HojaConfigMac` and the corresponding `HojaConfigIOS` product.
- The pinned official HHL browser app passed 21 operations against a freshly
  compiled production-handler virtual controller with optional host controls
  enabled, including calibration, profiles, save/restore, torn records and
  record-pool wrap. This exercises the ordinary HHL route; it does not emulate
  CoreBluetooth or the new secure service.

CoreBluetooth callbacks, service enrollment, a real save, console
reconnection, HHL coexistence and physical host-list persistence are not
emulated by these checks. The debug flow has no firmware update route. Do not
use this as evidence that native host management is ready for release or
install an experimental image without separate owner authorization.
