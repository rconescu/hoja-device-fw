# Production mapper host benchmark — 2026-12-30

The new opt-in [`bench-mapped-input.py`](../../tests/gcu-qualification/bench-mapped-input.py)
compiles the actual `mapper.c`, analog/hover acquisition and virtual settings
handlers twice: once without optional automation and once with the turbo and
V4 face-sequence code enabled. Both run the same synthetic trigger/stick stream
and produce the same nonzero mapped-input checksum. Each run samples 16,384
calls to `mapper_get_input()` after 2,048 warmups. Acquisition runs outside the
timed region. The script uses fresh, private temporary flash files, five
alternating runs per variant, and removes them on exit.

On an Apple M2 with Apple clang 21.0.0, `-O3`, the five base medians were all
42 host ns. The five optional-code medians were all 83 host ns. Base p95 was
42 ns in all five runs; optional-code p95 was 84 ns in four runs and 125 ns in
one. The Mac timer quantizes these short calls, so the 41 ns median difference
is a coarse host observation, not an RP2040 cycle count. Worst single samples
ranged from hundreds of nanoseconds to tens of microseconds in both variants
because this is a scheduled desktop process. Those outliers cannot be used as
firmware jitter measurements. The automation profile is disabled in this
fixture: the comparison measures the added default-path checks, not active
turbo or macro playback. V5 and output RGB are also outside this fixture.

The benchmark deliberately makes no gameplay latency claim. It omits the
physical input scan, Switch report serialization, USB/Bluetooth queue admission,
ESP32 radio scheduling and console reception. A representative optimized run
and one ASan/UBSan run passed. The existing production-mapper WebUSB session
regression also passed. No firmware or application artifact changed, and the
installed controller remained untouched.

Next performance evidence must come from synchronized physical input-edge,
report-acceptance and radio/USB delivery timestamps, with per-core busy time,
queue high-water and missed-report counts on the exact integrated image. This
host comparison alone does not justify a gameplay-path optimization or a new
polling rate.
