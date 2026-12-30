# Switch 2 supervised diagnostic session: 1798534805

Status: installed and awaiting the coordinated Switch 2 observation. The
installed pair is RP2040 1798534805 / ESP32 0xB005. The owner could not run
the requested test at the latest opportunity; no result has been inferred.
This diagnostic only changes the visibility of queued one-shot
LED cues during Auto's white connecting frame, and carries the uninstalled
4804 channel trace. It is not a wake or Change Grip/Order fix. Yellow still
means the bridge accepted wake advertising; white still means Classic
reconnection. The exact owner-local package is
`GCU-R4K-Local/GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534805`.

## Before any installation

1. Identify one normal `GCU 1` on the expected Mac USB port. Double-read
   installed RP2040 and ESP32 versions and all nine manufacturer blocks.
2. Capture and verify a fresh owner-private configuration, calibration,
   pairing and bootloader backup. Check the complete standalone recovery kit,
   package manifest and source-pinned UF2/BIN hashes.
3. Run the exact packaged `ClosedCaseRP2040.command probe`. Confirm that the
   updater checks its bootloader, private top flash and reviewed application,
   then returns to normal 4803 / B005 with nine unchanged blocks. This is an
   application-dependent entry check, not proof of nonbooting recovery.
4. Request explicit owner approval for this exact RP2040-only 4805 image.
   No approval for 4804 transfers to 4805. No automatic rollback or second
   flash is included. An application that does not boot may require hardware
   BOOTSEL access and opening the case, so retain the protected 4803 baseline
   and the owner-local recovery kit.

## One coordinated physical session after approval and installation

Verify 4805 / B005 and all nine blocks on the Mac, then unplug the GCU. Keep
the Switch 2, GCU and Mac nearby. A brief video showing the Power LED and
Switch screen is useful but optional. Stop after a failed start rather than
pressing Power repeatedly.

1. With the Switch 2 awake, start the GCU with A + Power and verify menu
   control and the battery display.
2. Short-press the console Power button to sleep it. Wait until the GCU
   Power LED is dark, then 30 more seconds. Tap one face button once; it
   should be inert. Hold A for one second, add Power for four seconds, release
   Power while holding A until the GCU first lights, then release A. Wait 25
   seconds. Record the LED colors in order, screen wake, time to menu control
   and whether the controller reconnects without a second press.
3. If step 2 succeeds, repeat that exact sleep/start once. If it fails,
   power on the console with its own button while the GCU keeps blinking and
   record whether menu control returns within 20 seconds.
4. Once the GCU controls an awake menu, open Controllers > Change Grip/Order
   twice, 10 seconds apart. Record each brief LED color and whether the GCU
   reclaims a player slot. Do not infer a user disconnect from purple alone:
   it denotes a peer-first HID channel close; the follow-up color can
   distinguish a later GAP reason.
5. Return the GCU to the Mac in normal USB mode and double-read versions and
   all nine settings blocks. A ship-mode power-off erases the RAM trace, so
   LED observations or video may be the only evidence from battery startup.

Interpretation: pink = startup mode ineligible; red = power/battery gate or
remote close; purple = saved-host gate or peer-first channel close; cyan =
radio/HCI/advertising setup; green = completed HCI advertising or explicit
remote channel disconnect; blue = Classic timeout. The phase and timing
matter because a color can represent more than one event. An HCI success cue
does not prove an RF packet was received by the console. The exact wake cause
and safe Grip policy must be determined from repeated observations before a
production fix is enabled.

## Offline trace-path check

The installed image's source initializes the retained diagnostic ring in
`cb_hoja_init()` before `boot_init()` and the battery power-on wake hook. Each
return from that wake hook records a stage when the diagnostic is enabled.
The Bluetooth task subsequently requests the one-shot cue, and the Auto
connecting renderer applies a pending notification to its active hold frame.
The existing host tests exercise the stage mapping and delayed cue scheduling;
they do not execute a complete LED-driver frame. Thus a blue Classic timeout
alone cannot establish which earlier wake gate passed or failed. The
coordinated owner observation above remains the discriminating physical check.
Do not change the wake policy or enable the Grip shutdown candidate from a
blue-only report without that evidence.
