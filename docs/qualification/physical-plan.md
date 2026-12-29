# Physical acceptance plan

**Historical plan, superseded for a booting controller.** This plan was
written for the original firmware pair and asks for SW14/SW15/SW16 access.
Do not follow those steps while the GCU boots. Use the
[current closed-case rule](../firmware-completion-roadmap.md#scope-and-test-economy)
and [owner procedure](closed-case-owner.md) instead. Hardware-button recovery
is reserved for a controller that cannot boot.

Begin with the original firmware. Keep a receipt of the console version, board model, USB mode and controller/radio version pair. Copy the local recovery folder and adjacent Private Calibration folder to a second local location. Use **Recover.command** self-test and check the private calibration archive offline. Leave all flash unchanged until the recovery paths pass.

1. **RP2040 ROM.** Use SW15 and SW14 to enumerate the RPI-RP2 drive and use the kit's menu option **1**. Record whether opening the controller is needed.
2. **ESP32 immutable ROM.** With SW16 held, use **2** to load the SRAM-only helper, then **3** to read the ESP32 flash ID. Do not select restore. Verify the CH340 route. Reset and confirm both original versions with **6**.
3. **Original pair baseline.** On Switch 2, exercise awake compatibility pairing and reconnect, USB modes, motion, LRA and LEDs. Use HHL Gamepad Config to recognize the controller and compare saved calibration. Record symptoms before any firmware change.
4. **Candidate deployment only after the review of the earlier checks.** Install the candidate UF2 through RPI-RP2 and migrate the radio to the pinned vendor B005 build. Follow the integrated guide. Verify both reported versions before playing. One fresh pairing may be required. Use current HHL config workflows for differences in stick, trigger and IMU settings.
5. **Console and legacy coverage.** In each available mode record console identity, button/axis operations, macro/mapping, HOME/Capture, motion, haptics, player/RGB indicator and startup mode. Test Switch compatibility USB and wireless, native wired GameCube, Steam/SInput, XInput and Slippi, and applicable GameCube/N64/SNES/Wii modes. Compare latency and polling to the matching baseline.
6. **Battery checks.** Compare at full, intermediate and low charge in Switch compatibility wireless and Switch 2 native wired mode. Compare external power/charging/full behavior while attaching/removing USB. Confirm the console UI updates naturally and record low-battery notification behavior. Measure against reference voltage or charge data within normal battery operating limits.
7. **Pairing, sleep and restart.** Check reconnect to the awake console after controller and console power cycles. Check idle sleep and behavior after manually waking the console. Record whether original and candidate respond differently to HOME while the console is asleep. This candidate uses the compatibility wireless mode.
8. **HHL tool.** Run its operation matrix on the physical candidate. Back up and restore settings, save and reconnect, test calibration, profiles, RGB, haptics and mode selection. Verify updater identification/offer behavior before considering deliberate updates. Schedule an explicit rollback test while a recovery path is known to work.
9. **Rollback rehearsal.** Restore A02C via ESP32 ROM, then RP2040 1752900969 via BOOTSEL. Reconnect and confirm both versions in **6**. Compare calibration with **7**, restore if needed using **8**, and reconnect again. Confirm original gameplay, configuration and controller settings in the documented scope.

Stop before experimental writes if either ROM recovery check fails. The [owner guide](recovery-owner.md) covers the standalone sequence and troubleshooting.
