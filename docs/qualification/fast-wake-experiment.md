# GCU-R4K five-second power-on wake experiment

## Scope

The owner requested an earlier GCU light-up and a five-second native wake advertisement because the installed `1798120003 / 0xB005` path can take about fifteen seconds from A + Power to Classic menu control. Keep that installed nine-second build as the physically tested reference. The new build is an **uninstalled, isolated RP2040 experiment**; ESP32 `0xB005` is unchanged. No physical wake, RF reliability, LED timing or gameplay latency claim is made for this image yet.

`GCU_WAKE_WINDOW_MS=5000` changes only the bounded native BLE advertisement duration from nine seconds to five. The same own-identity payload, 30 ms radio advertising interval, battery reserve gate, PMIC check, bridge start/reset sequence and Classic bond are retained. The reduced wait could start the subsequent Classic reconnection about four seconds sooner, but the Switch 2 has no advertisement acknowledgment available to this path. Missed wake beacons or interference could reduce reliability; physical trials must decide whether five seconds is sufficient.

`GCU_WAKE_EARLY_RGB=ON` initializes the existing mapper and configured RGB animation after the fresh battery safety check, then advances RGB at its normal rate while the RP2040 drives the wake exchange. A temporary white connecting pulse is cleared before normal startup. This makes local light-up possible while the beacon runs. It does not run Classic gameplay concurrently with the native advertisement: the bridge still changes from the native identity to the Classic identity afterward. Inputs, HHL configuration, profiles, haptics and the usual dual-core task loops start on the existing path after the hook. If early RGB fails, the installed build is the rollback.

## Offline qualification

- With the new options off and `SOURCE_DATE_EPOCH=1798120003`, a fresh target build remains byte-identical to the installed `1798120003` UF2: SHA-256 `36328aa3da63557992a606538b43feb1be9b1c67b2cdf36437003024380ea542`.
- Two separate Arm GNU 15.3.Rel2 / Pico SDK 2.2.0 target builds with the five-second window, early RGB and `SOURCE_DATE_EPOCH=1798120004` produced the same UF2 SHA-256 `ebeaaea5b786ecee15e2716be8bd8d123d44433b9d8e099d487c2edcc687f299` and BIN SHA-256 `43217cc3291869ac880263c5f7af6edbee56a2d59fedcf0d4fe3f3459934419f`.
- The linked target uses 442,884 bytes of 956 KiB application flash and 134,708 bytes of 256 KiB RAM: 112 more flash bytes and four more linked RAM bytes than the installed reference. Runtime peaks remain unmeasured.
- The actual board startup hook passed host ASan/UBSan cases for valid bonds and battery, missing bonds, wrong mode, USB/charging, invalid PMIC, low voltage, changed power source and advertising failure. The early-RGB branch called the local mapper/RGB setup and advanced the animation only after the safety checks; it cleared the temporary pulse on return. The default branch also passed.
- The compiled five-second RP2040 UF2 and ELF passed the linked hook test under rp2350js with modeled settings, PMIC, bonds, battery and radio calls. The same test passed against the exact installed reference UF2. The emulator logs unimplemented PPB writes and stubs actual RGB, PMIC and radio hardware; it cannot prove physical LED output, BLE advertising timing, console acceptance or reconnection latency.

## Physical gate

Before any write, verify exact package hashes, normal USB identity, `1798120003 / 0xB005` and a private current-configuration snapshot. A new persistent RP2040 write requires separate owner authorization. If authorized, install only the five-second RP2040 image using same-port software BOOTSEL; leave ESP32 untouched. Verify `1798120004 / 0xB005`, all nine active WebUSB blocks, HHL recognition and awake-console Classic control. Then test a single A + Power wake after 45 seconds of console sleep, a six-minute repeat and a manual GCU-off control. For each, record time from button press to RGB, screen wake and menu control, plus any wake miss or second press. Preserve and restore `1798120003` if the shorter window or early RGB regresses wake or gameplay. Do not infer better latency or reliability from the source or emulator alone.

## Authorized installation checkpoint

The owner authorized one `1798120004` RP2040 installation and rollback if needed. The Mac preflight read `1798120003 / 0xB005`, verified the package, recovery kit and private backup, and read all nine active WebUSB blocks. The application entered the same-port RP2040 ROM, but macOS initially did not mount `RPI-RP2` before the installer's timeout. **No UF2 was copied during that attempt.** A USB cable reconnect to the same port left the RP2040 in ROM and mounted `RPI-RP2`; the ROM serial, topology and board ID were verified. The exact packaged `1798120004` UF2 then transferred and the ROM drive detached. Normal USB returned as `GCU 1`, with readback `1798120004 / 0xB005` and all nine active configuration blocks byte-identical to the private pre-install snapshot. ESP32 firmware was not written. Wireless gameplay and wake timing remain pending physical tests.

The owner installer now handles this observed macOS mount delay by offering one same-port cable reconnect if the correct ROM is present without its drive. It still requires the ROM and drive before any copy. This installer-only correction does not change either firmware image.

## First wireless check

On the installed `1798120004` build, the owner confirmed ordinary Classic gameplay with the Switch 2 awake. The GCU illuminated after about four seconds of A + Power, but failed to wake the sleeping console. On a controlled check, the GCU had controlled an awake Switch menu before console sleep; the owner held A + Power for about four seconds, waited at least twenty seconds without a second press, and the Switch screen remained dark. This is a **physical wake failure**, so `1798120004` is not accepted as a wake release. The five-second window and early RGB were changed together, so this result does not isolate the cause. Rollback to the included physically successful `1798120003` image is authorized and pending the owner's Mac reconnect.
