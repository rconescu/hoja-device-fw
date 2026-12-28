# Secure BLE ATT frame transport qualification

The optional face-sequence SET request is a 54-byte secure frame. An ATT Write
Request adds three bytes, so a negotiated MTU of at least 57 is required.
The pinned FLOSS server offers 185 bytes. The Mac and iPhone clients check
CoreBluetooth's write-with-response capacity before sending this request.
The production secure characteristic accepts up to 78 bytes, and its callback
has separate ASan/UBSan coverage in `test-secure-gatt-source.sh`.

The new simulator sends a 54-byte frame through the actual FLOSS HCI/L2CAP,
ATT and GATT path to a 78-byte characteristic callback. It passes at negotiated
MTU 57 and 185. It first exposed an unrelated server defect: an incoming
57-byte Write Request at negotiated MTU 56 was accepted because the server
checked only its offered MTU. The replay script first verifies that the
unmodified source fails the targeted rejection test. It then applies
`0005-att-negotiated-mtu.patch`, which checks the per-link MTU;
all 3 cases then pass, as do the 11 nonperformance FLOSS suites. The patch is
SHA-256 `c5ad6e3a0ecfd2fd5ef56a206d37187f47557322d16fc02fdd0a96f937de6aa1`.

Reproduce with `sh scripts/test-floss-att-mtu-patch.sh`. The script applies
the hash-pinned patch to a disposable copy; the vendor checkout stays clean.
`GCU_FLOSS_ATT_MTU_GUARD=1` additionally selects it for a source-only RP2040
build when secure BLE and its bond/SMP prerequisites are enabled. That
combined target built with `SOURCE_DATE_EPOCH=1798412810`: UF2 SHA-256
`7ae1c152bb9efbdc04bb251cc3c793c729b92717bbeb551b2d078212ff170de5`,
448,268 bytes application flash and 133,388 bytes RAM. This image was not
installed or packaged for deployment.

The simulator uses a size-equivalent callback; it does not establish that
Apple and the ESP32 negotiate MTU 57 or higher on a real GCU. Physical radio
negotiation, authenticated enrollment, readback and manufacturer coexistence
remain open. The client must continue rejecting oversized writes locally.
