# FLOSS input report delivery under buffer exhaustion

The GCU's report timer asks FLOSS whether an input report can leave immediately, then constructs the freshest report and calls `floss_hid_send_input_now`. FLOSS may return `FLOSS_ERR_BUSY` even after that preflight: the shared packet pool can be exhausted between the check and allocation. The previous GCU code ignored the send result, advanced the Wii last-report timestamp and marked an input as sent. That could hide a missed report and defer the newest input until another timer tick.

The production GCU callback now marks the report sent and updates the Wii timestamp only on `FLOSS_OK`. On `FLOSS_ERR_BUSY` it leaves a pending request for the existing task poll. That poll generates a **new** report from current inputs; it does not retain a stale serialized packet. An invalid or closed-session send is not retried indefinitely. Under the optional FLOSS diagnostic flag, the busy case counts as a deferred report. No queue depth, polling frequency or battery policy changed.

The exact FLOSS simulator test in `tests/gcu-qualification/floss-host-sweep.c` opens an HID session, waits until `can_send_now` is true, exhausts the shared packet pool, confirms `send_input_now` returns `BUSY`, then frees the pool and sends successfully. Four simulator cases pass in the ignored `.git/qualification/floss-host-sweep-buffers.log`. This reproduces the premise and exercises the FLOSS API; it does not execute the full RP2040 HAL on a virtual board. Two combined RP2040 target builds compiled the corrected production callback and produced byte-identical UF2 files, SHA-256 `8a716388345f3fb8245749522f115e8756cc2ffdfb24ecd942d44c0560fd1102`. Their ignored logs are `.git/qualification/report-busy-combined.log` and `.git/qualification/report-busy-combined-repeat.log`. Neither image is an approved deployment candidate. Physical report timing and fault frequency remain unmeasured. The protected installed pair was not changed.

The compiled production callback regression now additionally checks the Wii
delivery timestamp at each step: it advances only after `FLOSS_OK`, not when
the pool reports `BUSY` or the connection reports `STATE`. It also verifies
that a failed exact-host profile handoff discards a pending retry before any
old-host input is generated. `test-report-gate.sh` passes under ASan/UBSan.
An 8,192-tick deterministic stress case now varies the simulated physical
input during repeated `can_send_now` denial and `FLOSS_ERR_BUSY` returns. The
same extracted production callback passes: successful sends carry the current
input and update the delivery timestamp; deferred sends do neither and leave
a fresh retry pending. This is source-level report freshness and congestion
coverage, not a measured Bluetooth latency distribution or a physical test.
