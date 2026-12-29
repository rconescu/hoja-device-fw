# GC Ultimate V1 requested LED frame telemetry

This is source-only and **not installed** in the protected controller. The
opt-in `HOJA_GCU_R4K_RGB_TELEMETRY` build option defaults to OFF. It adds one
read-only WebUSB request (`B9 01 00`) to the GCU V1 firmware. A valid response
is 42 bytes before the manufacturer's USB transport pads it to 64 bytes:

| Offset | Meaning |
| --- | --- |
| 0–1 | `B9 01` protocol ID and version |
| 2 | `00` pending, `01` complete |
| 3 | 12 physical LEDs |
| 4–5 | Little-endian frame sequence |
| 6–41 | Twelve RGB triples in physical LED order |

The RGB task copies the frame after manufacturer animation, notification,
brightness and gamma processing, immediately after requesting the same frame
from the LED driver. C11 atomics provide a bounded cross-core snapshot. It
does not read back the physical LEDs, measure their brightness, or alter the
animation, settings or flash. A request keeps sampling for at most 180 RGB
frames (about two seconds at the board's 90 Hz refresh). Without a recent
request the production RGB task performs one atomic load and no frame copy.
The Mac app requests at 2 Hz only during its 20-second USB input test. It
accepts exact version/count/status and zero-padded transport packets; older
firmware produces no recognized response, so the app continues to label its
lighting as a simulation. It clears the live frame when monitoring ends.

The 12 positions map through the board's existing six groups: stick ring
0–3, Power 4, B 5, Y 6, A 7, X 8. The final three positions are not
represented as invented groups. The D-pad is translucent plastic but has no
independent LED on this board. The app averages the four stick-ring values
for its single preview color. The physical center Power LED remains separate
from the Power button hit target.

Offline qualification: the opt-in RP2040 firmware compiled at 434172 bytes
flash and 131156 bytes RAM; the signed Mac app compiled; the full Swift test
suite, host-sanitized telemetry module, both default and opt-in production
WebUSB dispatch tests, and an offscreen render difference test passed. The
new screenshot is
[`controller-emeraldBlue-requested-led-frame.png`](screenshots/controller-emeraldBlue-requested-led-frame.png).
Physical LED correspondence, real USB readout, driver timing and gameplay
coexistence still require a separately authorized firmware installation and
supervised test. This test build is not a release candidate.
