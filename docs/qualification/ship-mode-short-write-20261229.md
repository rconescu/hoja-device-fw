# BQ25180 ship-mode short-write retry

The owner observed intermittent white-only starts after the Switch 2 slept
and the GCU appeared dark. No charger bus trace was captured, so a ship-mode
failure is a hypothesis, not an established cause of that wake defect.

Source review found a separate concrete failure path in the production
BQ25180 driver. Its bounded ship-mode loop retried a negative I²C result,
but stopped after a short result of zero or one byte. Neither short result
confirms delivery of the two-byte ship command. The personal HOJA library
branch now retries any result other than two bytes, retaining the existing
20-attempt limit, payload, PMIC configuration, and caller fallback. It does
not alter the charger protection thresholds or installed controller.

The host test compiles the production driver under ASan/UBSan. It confirms
first-attempt success, recovery after negative and short results, and bounded
failure after twenty short or negative results. It checks the exact register,
value, bus, address and timeout on every attempt. The RP2040 target builds
with the updated library in both optional diagnostic and flag-off control
configurations. Physical ship-mode success, current draw and any connection
to the reported white-only wake remain unverified.
