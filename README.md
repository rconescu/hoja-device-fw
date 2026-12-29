# hoja-device-fw

For the active GC Ultimate V1 work, follow the
[firmware completion roadmap](docs/firmware-completion-roadmap.md) and
[current closed-case guide](docs/qualification/closed-case-owner.md).
**If the controller boots, keep its shell closed.** Use the software reset,
RP2040 ROM/updater and ESP32 radio-upload routes; diagnose a failed USB route
with the shell closed. The hidden SW14/SW15/SW16 switches are a last resort
only when neither the controller application nor its updater boots.

The [original integrated candidate](docs/gcu-v1-integrated.md),
[historical recovery guide](docs/gcu-v1-recovery.md) and
[battery trial](docs/gcu-v1-switch2.md) remain as provenance. Their older
hardware-button instructions do not supersede the current operating rule.
