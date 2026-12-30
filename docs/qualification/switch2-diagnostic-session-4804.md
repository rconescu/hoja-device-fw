# Switch 2 diagnostic session for RP2040 1798534804

**Prerequisite:** separate owner authorization and verified closed-case install
of `1798534804 / 0xB005`. This is diagnostic firmware, not a wake or Grip fix.
Keep the shell closed and use no USB cable during the console observations.
The installer must confirm the pre-write source pair, fresh private backup,
protected flash and post-write versions and settings. A nonbooting application
may still require independent hardware ROM recovery.

1. With Switch 2 awake, start GCU using A + Power. Confirm menu control and
   battery display. Short-press console Power to sleep it. Wait until GCU
   Power LED is dark, then another 30 seconds. Hold A alone one second, add
   GCU Power for four seconds, release Power while holding A until GCU first
   lights, then release A. Watch for 25 seconds. Note LED colors *in order*,
   especially a short pink/red/purple/cyan cue, yellow advertising, a later
   green/red cue, and white reconnect. Note screen wake and menu control.
2. If menu control returned, repeat that exact sleep/start once. If it failed,
   wake Switch using console Power while GCU keeps blinking, then wait 20
   seconds and note whether menu control returns. Do not turn GCU Power on a
   second time during this observation.
3. Once GCU controls an awake menu, open Controllers → Change Grip/Order.
   Watch GCU for five seconds, recording whether it shuts down, reclaims a
   player slot, and any purple, green, green-cyan, blue or other brief cue.
   Repeat once after restoring normal menu control. Compare with one ordinary
   console sleep: the latter should fade without the Grip cue.

Yellow means HCI accepted advertising enable; it does not prove radio
transmission or console acceptance. Pink means startup mode was ineligible;
red is a power gate or interrupted advertisement; purple can be a bond/host
gate or peer-first HID close; cyan is a radio/advertising gate; a later green
means the advertised window completed. The Grip path uses purple for a
peer-first HID close, green for an explicit remote L2CAP close, and green-cyan
for a same-handle local ACL follow-up. A short video of the Power LED and
screen is useful because cues may be brief. The result must record observed
order and console behavior, not infer a wake packet solely from color.

After the observations, return the GCU to normal Mac USB mode. The B8 ring
may be lost on a full power cycle, so record the visible result before
disconnecting. Do not enable the default-off Grip shutdown policy or flash
another build solely from a purple cue; it can also precede ACL loss.
