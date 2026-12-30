# Leviathan Session A observation — 2026-12-30

Owner-supervised Switch 2 observations on the installed RP2040 `1798534805`
and ESP32 `0xB005` diagnostic, with no controller flash or settings write:

1. With the console awake, A + Power connected wirelessly, controlled a menu,
   and the Switch displayed the GCU battery indicator.
2. After console sleep and the requested wait, the prescribed A-then-Power
   startup gave one blue blink, then white
   blinking; the Switch screen stayed dark. No second GCU startup was made.
3. Powering on the console while the GCU kept blinking white restored solid
   LED and menu control within 20 seconds, without restarting the GCU.
4. Entering Change Grip/Order twice produced a brief **bright red** Power LED
   blink each time, followed by immediate reconnection. The player number was
   not separately recorded in this session.
   Ordinary console sleep faded the GCU lights without that red blink.
5. After sleep and full GCU power-off, connecting USB to the Mac with **no
   button held** lit the controller. macOS enumerated `GCU 1`. The exact
   package's read-only preflight confirmed GCU-R4K, both versions and nine
   consistent settings blocks. The USB RAM trace contained only the new boot
   and `mode ineligible`; the battery wake and Grip ring did not survive the
   prior power-off.
6. A separate read-only RP2040 ROM record-pool read found a valid own-identity
   native pairing record (sequence 12). Its saved host matches the active
   Classic host and the prior private host reference. Its key does not match
   that older reference. The program deleted its temporary private dump and
   automatically returned to the verified 4805/B005 application pair. The
   reference mismatch alone does not establish why the yellow wake cue was
   absent; the wake hook checks current record validity and host equality.
7. After a read-only software reset, a first battery startup using a brief A
   hold again showed blue then white and did not wake the Switch 2. About 30
   seconds later, the owner held A beyond the initial controller lights until
   the Power LED blinked orange. The Switch screen woke, the Power LED blinked
   green once, then white, and gameplay connected. This is one successful
   wake-to-gameplay handoff, not repeatability evidence. It also shows that
   holding A through the boot selection changes the outcome.

The required normal behavior is now explicit: when this controller's confirmed
Switch 2 is the selected/default paired host, pressing **Power alone** must
start the controller, send its own-identity native wake signal and then resume
gameplay. Holding A or any other face button is not an acceptable prerequisite.
The private pre-install gamepad block has wired and wireless defaults set to
Auto (`0xFE`); its wireless order is dongle, Switch, Wii, Steam. Only these
non-secret settings fields were inspected. Source review shows Auto begins in
N64 on battery and calls the power-on wake hook before switching to Switch
Bluetooth, so the first hook sees an ineligible mode. An explicit A hold can
select Switch Bluetooth at that first hook. This is a supported explanation
for the observed difference, but requires physical confirmation with the next
candidate. Source now dispatches the one-shot wake hook when Auto transitions
to Switch Bluetooth. No controller flash or setting write was made here.

These observations reproduce the wake and Grip defects and distinguish
ordinary gameplay reconnection from console wake. They do **not** identify
the skipped wake guard or the actual HID/GAP disconnect reason. A red cue may
represent a remote close, but the installed cue is not a complete protocol
trace. Keep the permanent Grip shutdown policy disabled until the event is
captured or otherwise distinguished from transient loss. Do not infer that
4808 passes these tests; it is uninstalled. The next physical diagnosis
should preserve and read the relevant wake-stage and disconnect events without
requiring a risky firmware change or opening the case.

The installed `1798534805` still requires physical qualification and does not
meet the Power-only acceptance requirement. The source change is not installed.
