# Mac controller studio: artwork and visual qualification

This is an application-only source increment. It does not alter the installed
`1798534803 / 0xB005` firmware pair or controller settings.

## Source and scope

The front is original generated product artwork guided by the owner's private
front photograph and HHL's public [assembled-controller gallery](https://handheldlegend.com/products/assembled-gc-ultimate-controller?variant=42603824840838).
The owner's photograph and HHL photographs are **not** in this repository.
Seven separate high-resolution shell renders, plus a thumb-cap layer, are
packaged as application resources. Their hues and shading are visual
approximations, not manufacturer color specifications. Custom appearance is a
local hue preview. It never changes controller hardware settings.

The front render has white translucent face buttons, white translucent D-pad,
white center controls, textured sticks, recessed gates, seams, screws and
visible white shoulder profiles. Color is composited **inside** the four face
button surfaces and the small Power-indicator window below the Power button.
The left-stick underlight is represented separately. The D-pad, C-stick and
triggers have no independent RGB group in `rp2040/gcu_1/main.c`, so the app
never invents one. RGB is a configured-lighting simulation, not live LED
telemetry. Orange input highlights remain separate from the RGB preview.

Transparent hit targets select individual controls without replacing the
photographic layer. The D-pad has four independent directions. While the
bounded USB input test is running, production raw-input and joystick reports
drive button presses, trigger clicks and stick movement. The installed device
returned both report modes in a non-writing physical transport check. The
window has not yet been tested with a person operating every control live.

The upper controller region remains centered above a horizontal, centered
navigation strip. The lower region retains the existing configuration pages,
USB reader and firmware handoff. The seven housing names match HHL's assembled
product listing. Owner-local appearance selections use macOS user defaults.

## Visual evidence and limits

Offscreen screenshots in `screenshots/` include
`controller-{emeraldBlue,fireRed,spiceOrange,indigo,boneWhite,symphonicGreen,charcoalBlack}-lit.png`,
`controller-emeraldBlue-unlit.png`, `workspace-live-input-simulated.png`, all
13 configuration categories in light appearance, selected dark pages, and
1000-, 1180- and 1440-point windows. The same resource bundle is copied into
the standalone Mac app. Render tests check that all seven housing outputs are
distinct and that synthetic live input renders. These are visual and simulated
tests, not confirmation of exact pigment or live RGB color.

Only the **front** view is offered. The former schematic shoulder/rear views
were removed because they cannot meet the requested realism or be verified
from the available reference. Rear geometry and trigger travel visualization
need trustworthy photographs or a supervised physical reference session.
Black-stick and user-selected component tint need a live visual acceptance
check. The translucent-shell toggle is not presented as a faithful physical
material simulation. Full interactive GUI, accessibility and device RGB
comparisons remain physical acceptance work. No controller write was made.
