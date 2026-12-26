# GCU-05 Switch 2 wake and power lifecycle checkpoint

**Status: Blocked on physical qualification.** The installed RP2040
`1798120004` and ESP32 `0xB005` pair was not accessed or flashed. Its observed
power-on wake, sleep shutdown, battery display and gameplay remain the protected
reference. The source change below affects only the off-by-default powered
HOME-standby build, which is not the owner's preferred ship-mode sleep behavior.

## Source defect and correction

The powered-standby loop sampled battery voltage at entry and every five
minutes. A HOME edge between refreshes could start the ESP32 wake exchange on
that stale voltage, even if the pack had since fallen below the 20% standby
reserve. A new negative-control test failed against the previous source on
the missing second sample. The board hook now obtains a fresh voltage reading
after HOME debounce and before enabling the wake radio, then resets the
periodic sample deadline. Implausible, unavailable or low readings stop the
standby path without advertising. Manual Power during the new sample still
exits toward ship mode; VIN arrival resumes normal firmware. No voltage,
charging, low-voltage-shutdown or PMIC register thresholds were changed.

The extra bridge sample can add startup delay to this optional path. The host
shim models the radio-start waits but does not establish real elapsed latency
or battery current. No latency or power-efficiency improvement is claimed.

## Offline qualification

| Evidence | Result and limit |
| --- | --- |
| Production standby hook, ASan/UBSan | Passed with host manual routing on and off. Covered low/absent second sample, five-minute low-battery refresh, immediate HOME, charge arrival during the second sample, manual Power, bond/host mismatch, PMIC error and failed radio exchange. The pre-fix negative control exited on the missing second sample assertion. |
| Production PMIC/shutdown and Switch reconnect policy | `test-power.sh` passed charge, unplug, rescue, no-cable, failed-read, recovered-PMIC and bounded reconnect cases. Battery CTest passed 2/2, including wired battery telemetry. |
| Production wake exchange and protected power-on hook | Wake HLINK/HCI protocol host test passed; power-on hook with early RGB and host selection passed. Neither tests RF reception by the console. |
| Compiled RP2040 reconnect callbacks | Native-standby single-host UF2 ran 16 callback scenarios in rp2350js, including HID suspend/resume, battery reserve, missing bond, configuration takeover and manual shutdown. The emulator reports an unimplemented PPB write and mocks peripherals. The same legacy-path test is not applicable to the all-options automatic-host build; that build uses a different route. |
| Actual HHL browser application | Pinned official app completed 21 checks against the previously qualified production-handler virtual controller. Configuration handlers were unchanged in this chunk. |
| Integrated optional target | Two clean, same-flag builds with `SOURCE_DATE_EPOCH=1798250800` matched at UF2 SHA-256 `32d924d8bfc4c8cc4491a1de19e4751454483cdc265d7f25c00f6302e41a3c38`; 460,924 B FLASH and 133,820 B RAM. Both outputs are ignored source-only qualification artifacts, not deployment packages. |

## Offline physical-trial package, not installed

The separate **single-host** powered-standby candidate was copied into the
ignored owner-local `GCU-R4K-Local/GCU-R4K-Standby-Qualification-b36d7fd/`.
Its pinned source is device `b36d7fd02433ff75b26164445f9c3a6622542e62`
and library `c0b6126f7d7c0b13ece9dfd54788c07a98d5d313`, with
`GCU_RECONNECT_GRACE`, `GCU_NS2_USB_ENROLL` and `GCU_NATIVE_WAKE` enabled and
`SOURCE_DATE_EPOCH=1798250800`. The candidate RP2040 UF2 SHA-256 is
`ef647cfdc399bc3809e54bb5cfa854952f37592a33f8ae41c77a0e5d9306ee88`;
the BIN SHA-256 is
`328cf264e1a7922b78472fef2ff8fd8a65c2a99a4ee1152093e9a1969e0c9acf`.
The all-options build in the table above is a different, uninstalled artifact.

An ignored, owner-local 33-file guided package at
`GCU-R4K-Local/GCU-R4K-Enhancement-GCU05-b36d7fd/` references this exact UF2,
the protected installed pair and the unchanged ESP32 `0xB005`. Its 33 package
checksums and the candidate's four checksums passed. The exact packaged
`Installer.command` plan from installed to experimental exited successfully
without a controller operation: RP2040 write required, ESP32 write not required,
automatic execution disabled. The packaged `RecoveryPlan.command` mapped an
interrupted RP2040 write to restoration of the pinned installed RP2040 UF2,
without an ESP32 restore. The native macOS app's exact owner-package plan
selection passed 5/5 tests. These are package and software checks, not a live
ROM or installation trial. The package stays out of public Git because its
compatibility manifest is owner-local. Its `candidate.json` explicitly records
`deployment_authorized: false`.

At this checkpoint, the Mac did not detect the GCU over USB. The owner asked to
continue without it. Therefore current installed versions, settings and
calibration could not be read again, and neither ROM path could be checked
against this exact candidate. Previously observed recovery access is historical
evidence, not a substitute for the non-writing preflight before any deployment.

## Physical acceptance still required

1. Preserve the installed pair and current private settings. Before considering
   any new image, verify both independent ROM recovery routes without writing,
   package integrity, hardware identity and calibration backups. The GCU-04
   `hosts-v1` deployment gate is still closed; do not install the all-options
   build as a shortcut.
2. Under separate deployment authorization, install a specifically reviewed
   RP2040 candidate and confirm the expected RP2040/ESP32 versions, all nine
   configuration blocks and HHL recognition. Do not change the ESP32 image
   unless separately justified and authorized.
3. On the Switch 2, measure repeated ship-mode sleep → A + Power wake →
   gameplay return, including a six-minute sleep, low battery and charging
   transitions. If powered HOME standby is ever proposed, measure its actual
   standby current, fresh-sample delay, HOME wake, manual ship-mode shutdown
   and charger arrival separately. Check calibration, battery indicator and
   wireless stability against the installed baseline.

Until those trials pass, this source increment is offline-qualified only.
The optional powered-standby feature is not physically accepted. No change in
this chunk provides evidence of native Switch 2 gameplay identity or Switch 1
wake.
