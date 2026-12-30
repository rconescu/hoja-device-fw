# Leviathan

<img src="apps/HojaConfig/Sources/HojaConfigApple/Resources/Leviathan/Color/PNG/Leviathan-Horizontal-On-Light.png" alt="LEVIATHAN emblem and wordmark" width="420">

**Leviathan** is independent custom firmware and companion software for the
HandHeldLegend GC Ultimate V1 (GCU-R4K). It is not an official HandHeldLegend
or Nintendo product. The hardware, manufacturer protocols and original
upstream projects retain their names and attribution.

The existing Mac application is built with
`sh apps/HojaConfig/build-mac-app.sh`; the output is
`apps/HojaConfig/.build/Leviathan.app`. This is a development build, not an
instruction to replace an installed application or flash a controller.
The optional firmware source can be built with
`PICO_SDK_PATH=/path/to/pico-sdk-2.2.0 sh scripts/build-gcu-v1.sh`.
The installed diagnostic and release gates are described in the
[firmware completion roadmap](docs/firmware-completion-roadmap.md).

**If the controller boots, keep its shell closed.** The
[closed-case guide](docs/qualification/closed-case-owner.md) covers
software-entry maintenance and the separate hardware recovery boundary.
No source build or app preview establishes physical Switch 2 acceptance.

The [brand guide](docs/brand/leviathan.md) identifies the approved v2 assets
and the compatibility names that must remain unchanged. The
[Mac capability matrix](docs/qualification/mac-app-capability-matrix.md)
records implemented, simulated and physically unverified functionality.
The [original integrated candidate](docs/gcu-v1-integrated.md),
[historical recovery guide](docs/gcu-v1-recovery.md) and
[battery trial](docs/gcu-v1-switch2.md) remain available as provenance;
their older hardware-button instructions do not override the current
closed-case rule.
