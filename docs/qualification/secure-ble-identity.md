# GCU-07 authenticated identity read (source-only)

The optional secure BLE service has a read-only IDENTITY operation. After an
authenticated level-4 session, it returns the RP2040 build timestamp and the
cached ESP32 version in the same nonce-and-sequence-bound reply protocol used
for STATUS and CONFIG_CHUNK. A response remains pending until an exact ACK.
The production ATT callback does not read flash or reset the ESP32. The debug
Apple enrollment probe checks the reply and reports the two version numbers.

Qualification on the committed source:

| Check | Result |
| --- | --- |
| Production GATT callback fixture, ASan/UBSan | Passed: exact values, repeated read, pending-reply rejection, malformed payload, ACK and 50,000 malformed frames. |
| Swift secure codec | Passed: session binding, endianness, nonzero pair and malformed reply. |
| Full Swift suite | 64 Core tests with one owner-local test skipped; one Apple test passed. |
| Native apps | Mac release app and unsigned iPhone app bundles built. |
| RP2040 target | Default and all-option firmware built using pinned SDK and `SOURCE_DATE_EPOCH=1798412810`. |
| Official HHL Gamepad Config | 21 browser-to-virtual-controller checks passed against the production USB/settings handlers, including calibration, save/restore and flash faults. |

GCU 1 UF2 SHA-256: default
`aedf57978a91cc309af363037c27a083c5b2826ad3582c5c989c6e6ba22cf9c6`;
all-option
`ca6b6d6d5923e47503004f7ff2e8d8e2611022561092e3d2736afefe526f0f7c`.
An independent second all-option build produced the same UF2 hash.
These are ignored qualification builds, not installer images. No physical
firmware write was performed. The installed pair does not expose this service.

The ESP32 number is a cached transport value, not a flash digest. Actual BLE
pairing, read timing, radio coexistence, HHL coexistence and app interaction
remain physical qualification. This change does not resolve the separate E14
Change Grip/Order disconnect behavior.
