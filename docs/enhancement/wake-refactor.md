# Production wake radio refactor: offline qualification

The installed `1798120004 / 0xB005` pair remains untouched. The enhancement branch links [`wake_radio.c`](../../rp2040/gcu_1/wake_radio.c) for the GCU-R4K power-on and powered-standby builds. The 1,028-line [`radio_probe.c`](../../recovery/ram-standby/radio_probe.c) remains in the SRAM diagnostic tree and is not linked into the new production target. Both use the same HLINK frame transport, ESP32 `0xB005` bridge check, 1 MHz I²C exchange, PMIC recheck, own-identity radio start, HCI reset/address verification, 30 ms native BLE advertising parameters, and bounded 5,000 ms window for the currently selected power-on build. After advertising, the application still resets the bridge before ordinary Classic gameplay startup.

The host protocol simulation compiles and executes the production control path with mocked HLINK, HCI events, PMIC power and clock. It checks command ordering, battery sampling, native own address, advertisement enable/disable, LE connection/disconnect, wrong bridge, wrong address, radio-start timeout and power interruption. ASan/UBSan passed. The existing power-on startup and powered-standby fault tests passed. These simulations do not exercise real I²C timing, ESP32 firmware or console RF behavior.

An identical-flag, identical `SOURCE_DATE_EPOCH=1798120012` RP2040 target comparison used `GCU_RECONNECT_GRACE=ON`, `GCU_NS2_USB_ENROLL=ON`, `GCU_POWERON_WAKE=ON`, `GCU_WAKE_WINDOW_MS=5000`, and `GCU_WAKE_EARLY_RGB=ON` with the same library checkout. Both targets linked successfully:

| Source | FLASH | RAM | UF2 SHA-256 |
| --- | ---: | ---: | --- |
| Pre-refactor diagnostic-linked source | 443,452 B | 134,676 B | `7bacfbfdfba2bc1c478b87c73709a2d62ad9762d0fc7f71d92e73d391890ab47` |
| Extracted production wake source | 435,220 B | 132,800 B | `51887dde99d2b65d6cbe34d618374b3795d5d846b8233f27e9c5cc9c42fc21ca` |

The new source uses 8,232 fewer FLASH bytes and 1,876 fewer RAM bytes in this build. The build artifacts are source-only qualification outputs under `.git/qualification/enhancement-{foundation,wake}-build`, not installation packages. The source refactor needs physical wake, reconnect, battery, HHL, and latency regression checks before it can replace the installed firmware. RF reliability and input latency cannot be inferred from memory use or host simulations.
