# GCU-R4K power-on wake candidate

## Requirement and current state

The owner wants the GCU to **shut down when the Switch 2 sleeps**. On the next battery-powered **A + Power** startup, the controller should send its own enrolled native wake advertisement, then reconnect as the already paired Classic Switch controller. HOME-only wake from a truly powered-off GCU is not expected: ship mode removes the RP2040's ability to scan HOME. The installed `1798120001 / 0xB005` pair remains untouched and does not reliably wake the console. The previous uninstalled `1798120002` powered-standby callback fix is preserved in source history but no longer matches the requested power behavior.

## Design under offline qualification

The new opt-in build enables `GCU_POWERON_WAKE=ON`, `GCU_NS2_USB_ENROLL=ON` and `GCU_RECONNECT_GRACE=ON`, with `GCU_NATIVE_WAKE=OFF`. Standard HID SUSPEND, a missed HID disconnect observed through GAP, or an expired bounded saved-host reconnect window takes the normal ship-mode shutdown path. If none of those events occurs, firmware still cannot infer console sleep solely from the five-minute RGB idle light change. The source does not claim to have resolved that physical transition yet.

The boot hook runs after mode, PMIC and fuel gauge initialization and before either transport starts. It requires an explicit Switch Bluetooth boot selection, both existing bonds, battery power and a valid raw battery reading of at least 20%. It starts the unchanged ESP32 `0xB005` bridge with this GCU's enrolled native identity, transmits the same addressed advertisement that woke the display in the SRAM trial, then resets the bridge and resumes the normal Classic startup. USB, configuration, pairing, Auto, legacy modes, missing bonds, power faults and low reserve skip the wake attempt. Failure to advertise does not erase either bond or prevent the ordinary Classic startup. The current wake window is the previously tested nine seconds; reducing that delay requires physical timing evidence.

The target image and host tests establish code paths, not Switch 2 acceptance, sleep-event delivery, battery current or automatic gameplay after a real power-on wake. The installed firmware is unchanged. A separate owner-authorized RP2040 flash and timed physical acceptance sequence are required before calling this solution reliable. ESP32 `0xB005` needs no write.

## Tests and acceptance boundary

- The target built twice from separate output directories with pinned Arm GNU 15.3.Rel2, Pico SDK 2.2.0 and `SOURCE_DATE_EPOCH=1798120003`. Both UF2 hashes are `36328aa3da63557992a606538b43feb1be9b1c67b2cdf36437003024380ea542`; the BIN hash is `39472ea1f4aa8a21fc84e0c44a960953419724aced86df6c3ae4670dc48c2de2`. Linked resources are 442,772 bytes of 956 KiB application flash and 134,704 bytes of 256 KiB RAM; runtime peaks are unmeasured. With all feature flags off, the preserved `1798035900` UF2 still hashes to `a9ff9b953c90767ec441dc75b5d97e4a51b71e58bc6819066114738547d49e53` byte for byte.
- The actual board startup hook passed ASan and UBSan host cases for valid bond, no bond, wrong mode, USB/charging power, invalid PMIC, low voltage, power arrival during startup and a failed advertisement. Linked RP2040 HID, GAP and grace callbacks passed 16 modeled disconnect/suspend cases. These mocks do not execute the ESP32 RF path or model the Switch console.
- The nine-second advertisement, RF acceptance and real sleep-shutdown event are **not** established by host mocks. On a controlled physical trial, first verify versions and calibration, then confirm ordinary gameplay, console sleep followed by actual controller power-off, A + Power from battery, display wake and automatic gameplay. Repeat after several minutes and a controller power cycle. Test manual Power shutdown and an awake-console startup as controls. If the GCU never shuts down after sleep, capture which HID/ACL event is absent before another firmware change.

Persistent firmware installation requires fresh owner authorization. The existing recovery kit and the installed `1798120001` image remain available for rollback.
