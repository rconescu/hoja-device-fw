# GCU-07 WebUSB sink claim qualification

The shared WebUSB configuration reply sink previously checked its current owner and then changed it in two separate steps. A concurrent transport could claim the sink between those steps, allowing a stale close or secure enrollment to replace that newer owner. The library now claims an even session generation with an atomic compare-and-swap before changing the sink. A conditional close must hold the exact captured generation; the secure BLE nonce handler claims the previously empty session in the same way and fails closed if another transport took it. Ordinary HHL wire packets and configuration layouts are unchanged.

The compiled production WebUSB fixture passed ASan/UBSan and ThreadSanitizer, including 200 two-contender empty-session claims and 200 stale-close versus new-owner races. A production secure GATT callback fixture injects an interloper between the empty-session observation and claim; it passed under ASan/UBSan and left no active secure channel. The pinned official HHL app completed 21 browser-to-production-virtual-controller checks, including calibration, profile and persistence flows. The protected power-on-wake target built with optional features off (UF2 SHA-256 `1e577e9f53718196b2213ccd497b4dd0394e8486350ca8572976e3f03aaadde7`, 438,340 B application flash, 133,040 B RAM). A combined opt-in power-on-wake, secure BLE, Classic/LE bond patches, RGB, host routing, automation and grip-shutdown candidate built (UF2 SHA-256 `883e01dbba3654cd63cb7af9295ea1c1658f55e940907bc20b0d196005b6e327`, 473,100 B flash, 137,448 B RAM). These are uninstalled integration artifacts.

This establishes source-level atomic claim and release semantics under the test scheduler. At this checkpoint, in-flight send overlap, legacy BLE/dongle pointer-only release and physical Apple/HHL/gameplay coexistence remained open. The installed RP2040 and ESP32 images are unchanged; secure-service installation still needs separate authorization and physical qualification.

The next isolated library change replaced the pointer-only close in ordinary
BLE configuration and dongle stop with their captured session generation. A
production BLE callback fixture passed the same-pointer new-claim/stale-close
case under ASan/UBSan; the generic WebUSB fixture passed under ASan/UBSan and
ThreadSanitizer. Protected power-on-wake and combined opt-in target builds
passed at the same source epoch, with UF2 SHA-256 values
`ec8302a9b76987e1290575c52d87834f98a4bfecf7cefe1ca325fde4215dda80`
and `aeea85e04f4d9103aa0486b70ccbf61a2932d0d49d280135b4f8c4c7a625a85e`.
The official HHL virtual app was already checked against the unchanged
manufacturer packet handlers, so it was not repeated for this close-only
change. A send that began before handoff may still need transport-specific
session validation, particularly when the BLE or dongle sink pointer is reused.

The following source-only change adds final-send session checks to ordinary
BLE configuration and the dongle. An extracted production dongle callback
test now rejects an old session after same-pointer reclaim and after a forced
handoff inside its bounded poll wait. The production BLE GATT fixture rejects
a stale reply after same-pointer reclaim; both passed under ASan/UBSan. The
compiled WebUSB fixture also passed. Protected and combined target UF2
SHA-256 values are
`7b8de72928c4350e3ab89620d17109bbadb558ffee7734ba0831bb540309fb67`
and `98eac7de6d3e08121d1733264bb9be45dd12e8012529dd27cda441a26e3f814c`.
This narrows the handoff window but cannot revoke a packet after it has been
accepted into a radio queue. A claim racing inside one transport send call
and real BLE/dongle links still require physical evidence.
