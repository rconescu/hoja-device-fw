# Automatic Mac access: closed-case qualification plan

Status: source audit and existing observations only. No E15 firmware change or
new controller installation is authorized by this plan.

The installed 4805 firmware uses the manufacturer boot selector. With the
saved **wired default Auto**, `boot_resolve_default()` and
`autodetect_boot()` choose USB on external power unless an explicit mode or
saved runtime reboot request takes precedence. In USB Switch and SInput
modes, `transport_usb_init()` enables the manufacturer WebUSB interface.
Normal closed-case updater entry and return over that interface have already
been observed without holding A for the software reboot.

A different path applies when the controller is already running wireless
gameplay: only the Bluetooth transport task is initialized. Earlier physical
observation found that plugging this running controller into the Mac did not
enumerate `GCU 1`; a power cycle and USB startup were needed. The source
confirms that the USB configuration interface is not running concurrently.
External power by itself does not identify a Mac. The same USB power can be
present while a GameCube/N64 bus or Switch gameplay is active. Unconditional
USB takeover is therefore not a safe E15 implementation.

## Next non-writing physical check

1. With the GCU off, unplug USB and confirm its Power LED is dark. Connect
   it to the same Mac USB data port **without holding A or any other GCU
   button**. Wait 10 seconds. Record whether it lights, enumerates as
   `GCU 1`, and whether the Mac app can read both firmware versions. If it
   does not power on, press only Power long enough to start it, leaving USB
   connected, and repeat the observation.
2. From the ordinary Mac connection, use the existing non-writing updater
   probe and verify that its software reboot returns to `GCU 1` without a
   button hold. This check already passed for the 4805 installation preflight;
   repeat it only if the cold-attach behavior or firmware changes.
3. Later, in one coordinated console session, observe Mac USB enumeration
   while the GCU is already running Switch 2 wireless gameplay. Do not
   request a mode change; record whether a USB descriptor appears and whether
   gameplay or charging changes. The prior result was no `GCU 1` interface.

These observations separate a cold-start input-selection defect from the
missing concurrent-management transport. The latter requires a deliberate
host handshake or similarly bounded mode transition, with negative tests for
Switch, XInput, Joybus, Wii and charging-only connections. The Mac app should
offer a transition only when a management endpoint actually exists. A
booting-application software request is not an independent ROM recovery path.
