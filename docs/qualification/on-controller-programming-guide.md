# GC Ultimate on-controller programming guide

**Development build only.** The installed `1798534805 / 0xB005` pair does
not contain these controls. This guide describes the opt-in source build; it
is not a recommendation to install it before physical qualification. Normal
Plus+Minus short release continues to open the HHL configuration path.

```mermaid
flowchart LR
    A[Hold Plus + Minus<br/>3 seconds] --> B[Release both<br/>cyan readiness blink]
    B --> C[Face: toggle turbo<br/>D-pad Up or Down: rate<br/>Capture: hold or toggle]
    B --> D[Hold digital ZL + face or D-pad 1 second<br/>release both, record<br/>Capture saves; Minus cancels]
    B --> H[Hold Plus + digital ZL or ZR 1 second<br/>release both, record<br/>Capture saves; Minus cancels]
    B --> E[Hold digital ZR + face or D-pad 1 second<br/>clear profile macro]
    B --> F[Hold Capture + source 1 second<br/>release, press target within 3 seconds<br/>Switch face, D-pad, L/R only]
    C --> G[Hold Plus + Minus<br/>3 seconds to exit]
    D --> G
    H --> G
    E --> G
    F --> G
```

Every gesture requires a full release before the next gesture. The four face
buttons are the physical A, X, B and Y positions. The macro recorder stores
one Switch-only sequence per profile, at most eight steps over two seconds.
Face triggers use V3; a face-only V3 recording also plays in compatible
GameCube, Slippi, SNES, XInput and Steam Input modes on `GFM1` firmware.
On `GFM2` firmware, a face or D-pad trigger with only face/D-pad outputs also
plays in those modes. Shoulder and digital-trigger output remains Switch-only.
D-pad and digital shoulder triggers use V4. Plus + digital ZL/ZR selects the
two physical digital shoulder inputs while programming mode is already active;
their default Switch mappings are L/R. This gesture is not a boot chord and
does not change the external recovery routes. Analog trigger stages cannot be
assigned from this recorder. Recording follows the physical source's current
digital Switch mapping. If that source is mapped to an advanced or analog
output, the controller rejects the save and keeps the prior sequence.
The remap editor changes only the active profile's Switch button mapping; it
does not alter HOME, Power, Plus, Minus, Capture, analog triggers or other
controller modes. Selecting the same physical source as target restores that
source's board-default Switch output. Profile zero rejects turbo and macros.

| Indication in the development build | Meaning |
| --- | --- |
| Cyan slow blink | Programming mode is ready. |
| Green selected face | Turbo editing; green result flashes mean enabled or saved. |
| Cyan result flashes | Turbo disabled. |
| Purple selected face | Macro arming or recording. |
| Cyan fast blink | Remap or macro clear gesture. |
| Purple result flashes | Gesture canceled. |
| Red result flashes | Invalid operation or storage failure. |

Programming cues appear only while connected and yield to battery, charging,
connection, recovery and update indications. Colors and timing still require
physical verification. The input gesture is suppressed from gameplay while
programming mode is active. Successful settings writes use the existing
profile and automation records; interrupted writes need physical qualification.
