# Authenticated console-host metadata read (source only)

The opt-in secure BLE service now admits the existing `0xB1` version-1
three-byte host metadata request when `HOJA_GCU_R4K_HOST_CONFIG` is enabled.
It carries the unchanged 17-byte WebUSB response through the level-4,
nonce-and-sequence checked result/ACK route. Invalid versions and trailing
request bytes are refused before dispatch. `0xB2` host edits, manufacturer
block writes and firmware updates remain outside this secure subset. The
normal HHL characteristic and the installed controller firmware are unchanged.

The production GATT callback fixture, compiled with host configuration,
RGB, turbo and face sequence flags, passed ASan/UBSan. It checked valid
`0xB1` admission, malformed `0xB1` rejection, sequenced delivery of a
17-byte result and ACK, and unchanged `0xB2` rejection. The shared Swift
codec accepted and decoded the host header through the same bounded reply
format, rejected malformed requests and a stale sequence; the complete Swift
test suite and release builds of both Mac and iOS products passed. An opt-in
RP2040 target with the three pinned FLOSS bond/SMP patches and negotiated-MTU
guard linked at `SOURCE_DATE_EPOCH=1798412810`:

- GCU 1 UF2 SHA-256: `13f7dffff9a471bb3bc8dc49d1138215899576a4b5e0d0f085bb65ffa6cd7a81`
- GCU 1 BIN SHA-256: `28417b82c7cecc87915998e23f570e28409d3d1ab81f030208308d1b00c3dfcc`
- Linker estimate: 454,372 bytes application flash; 132,320 bytes RAM.

The debug Apple diagnostic now offers an explicit host-list toggle. It reads
the header and ordered rows twice through the secure command/result/ACK path,
publishes the list only after both complete passes match, and shows only a
count in the view. A failed or interrupted read clears partial metadata.
The pure Swift reader passed four focused tests covering changed rows and
headers, unavailable storage, an empty list and the four-host boundary. The
full shared suite passed 83 core tests with one owner-local skip and two Apple
tests; both Mac and iOS release products built. CoreBluetooth timing and live
pairing remain untested.

The firmware build is an ignored local qualification artifact under
`.git/qualification/secure-host-metadata`; it is not an installation package.
The ordinary native app still uses the legacy token path for host management,
so this increment does not yet make host metadata confidential on the radio.
Physical authenticated pairing, Apple/CoreBluetooth exchange, HHL coexistence and
Switch 2 wake/gameplay regression remain unverified. No controller write was
performed.
