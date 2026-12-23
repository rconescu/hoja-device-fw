# GCU-R4K performance engineering

## Target matrix and host scheduler measurements

The ARM Thumb benchmark ran the exact input function from the compiled build of stock GCU 1, candidate 1798029733 and candidate 1798031577. It applied 4,096 deterministic patterns covering the matrix inputs and power button. It injected the same trigger ADC outputs and checked both calls and all six **15 μs** column-settle boundaries. It compared all output bytes. Emulated instruction timing excludes the ADC and wait implementations and does not model flash-cache stalls.

| Version | Minimum | Median | P95 | P99 | Worst | Identical outputs and settle sequence |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| Stock / prior candidate | 242 | 242 | 242 | 242 | 242 | Yes |
| Build 1798031577 | 210 | 210 | 210 | 210 | 210 | Yes |

Units are modeled target cycles. Saving 32 cycles corresponds to approximately **0.24 μs** of processing at the configured 133 MHz. It does not remove the 90 μs of settling or the trigger conversions. The optimized scan takes a single GPIO input-register snapshot per row, so the three values in each row share the same observation. It preserves the six sequential rows and their waits.

The deterministic host scheduler benchmark compiles the production scheduler. It assigns one synthetic microsecond to each time read and injects identical functions for input/motion, display/battery, configuration writes and send work. A synthetic cycle reports at modeled USB/bus/BT intervals. The firmware's send-time guard is enabled only in the Bluetooth-rate cases. CPU work percentages refer to the fixture's share of modeled scheduler time, not RP2040 utilization. The improved scheduler avoids unnecessary end-time reads on rapid and unmeasured recurring tasks. It retains timing for measured tasks and diagnostic builds.

| Modeled interval | Typical use | Timer reads per loop, prior → new | New report rate | Missed full slots, prior → new |
| --- | --- | ---: | ---: | ---: |
| 1 ms | USB/retro fast-case schedule | 5.083 → 4.073 | 999.985 Hz | 0 → 0 |
| 2 ms | Alternate USB or legacy case | 5.039 → 4.034 | 500.000 Hz | 0 → 0 |
| 4 ms | Native wired GameCube report scheduling | 5.025 → 4.022 | 250.000 Hz | 0 → 0 |
| 8 ms | Switch compatibility Bluetooth | 5.014 → 4.012 | 124.997 Hz | 0 → 0 |
| 10 ms | Wii Bluetooth | 5.135 → 4.130 | 99.998 Hz | 0 → 0 |

[Raw offline results](continuation-results.txt) list minimum, median, P95, P99 and maximum event-to-report delay and report-spacing jitter. Some latency percentiles increased slightly under identical synthetic load, and some improved. These measurements support lower timer-read overhead and narrower worst-case modeled jitter at several intervals. They do not establish shorter end-to-end input latency. The board clock, USB report intervals, Bluetooth negotiation and motion cadence are retained.

## Other hot paths and bottlenecks

| Area | Observation and decision |
| --- | --- |
| Trigger ADC / sticks | RP2040 DMA averages eight samples per trigger; stick reads use external MCP3002 devices on the same SPI bus as the IMUs. Core 0 owns continuous stick processing. The shared SPI mutex preserves chip-select and transaction correctness. The release removes one unused calibration scan and keeps sampling, filtering, acquisition order and the physical settle delays. |
| Button stability | The board scan and upstream input mapping keep their previous electrical dwell and digital behavior. No new debounce rule is inferred without switch bounce measurements. |
| RP2040 CPU / IRQs | Core 1 handles the report task and connected-device work. An unused volatile timestamp write on both cores was removed. Shared-lock latency, ISR execution time, flash-busy periods and per-core utilization remain physical measurements. The intentional 20 μs ESP32 turnaround wait remains intact pending physical I²C timing. |
| USB / legacy buses | The firmware preserves report modes and USB identities. Native GameCube uses its 4 ms schedule, and Steam/XInput/Slippi descriptors retain upstream policies. Physical host interrupt polling, IN readiness, lost frames and retro bus turnaround were not estimated from enumeration. |
| Bluetooth transmit / queues | Compatibility timing and flow control are from the retained FLOSS/HCI implementation. The stock radio remains identical. HLINK stress covered CRC errors, lost/duplicate frame effects, full queues, consumer refusal and peer restart. No traffic-rate increase or scheduler changes were applied to the radio. |
| ESP32 runtime | The stock bridge runs its priority-20 bridge task and priority-5 UART console task on core 0. ADC reporting is scheduled at a one-second interval. HCI loss and a quiet RP2040 cause radio recovery. Espressif emulation verified actual startup and firmware update/restore. Its RF and I²C model does not establish radio duty cycle, CPU utilization or worst-case packet latency. |
| RGB / rumble / charger / settings | DMA drives RGB and haptic stream. The scheduler model covers concurrent recurring work, motion and saves while preserving the launcher's flash-safety behavior. The true contention and power cost on the R4K still require physical measurement. |

HLINK delivered 10,000 packets in each deterministic stress case. Delivery is measured in exchange counts, including queueing under intentional saturation. The clean case measured **4/173/174/174/175** exchanges and the fault case **4/182/196/205/226** (min/P50/P95/P99/max). The cases recovered from reconnect with a new session and delivered every accepted packet exactly once. This is protocol coverage, not radio latency. The 1 MHz I²C wire-time estimate from the implemented transaction is at least 614 μs per write/read exchange including the 20 μs turnaround; hardware IRQ and clock effects add to that floor.

On hardware, compare both version pairs using the same USB host, console, wireless mode and calibration. Measure physical input-to-report distributions and report counts at each rate with RGB, charge telemetry, motion and haptics active. Use the source timing and stress evidence here to decide which traces require further changes.
