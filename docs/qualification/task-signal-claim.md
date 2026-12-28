# Scheduler report-signal claim (E09/E12)

The core-1 scheduler previously read a volatile report signal, reset its
cycle, then cleared the signal. A report interrupt on the other RP2040 core
or in an interrupt handler during that reset could set the same byte, only to
have the later clear erase it. The consequence is a missed cycle restart and
potentially delayed fresh input. No physical missed report was attributed to
this race.

`tests/gcu-qualification/task-signal-claim.c` injects the second report signal
from the production scheduler's time hook exactly while `_tasks_reset_sm()`
runs. With library `a274af976b473f90fd9ad7078401449a373cd7e2`, the
second required input cycle never runs. The corrected source claims an atomic
boolean before resetting the cycle; the same test observes the second cycle.
Both cases pass ASan/UBSan. The frame signal uses the same atomic claim, while
its existing completed-cycle gate remains unchanged.

The flags carry no data payload. A relaxed byte load avoids a hardware
spinlock on the common no-signal pass; a pending signal uses atomic exchange.
The compiled RP2040 target links the exchange helper and its `tasks_run`
disassembly takes that branch only for a nonzero flag. Back-to-back signals
that arrive *before* a claim remain intentionally coalesced, as with the old
boolean protocol. This change does not alter sampling, polling interval,
report serialization, or battery behavior.

The source-only default GCU 1 build passed with 432,468 bytes of flash and
131,216 bytes of RAM reported by the linker. Two builds with
`SOURCE_DATE_EPOCH=1798500000` produced the same UF2 SHA-256,
`5faaecc337632644a92b9a85a4417007e7bd067a0e9b9df4b79467f2ef70542f`.
The five-window synthetic scheduler benchmark reports identical rates,
event-to-report and jitter distributions against the immediate pre-fix
`a274af9` source, with zero missed full slots in either version. Its host model
does not price the RP2040 spinlock or
measure controller-to-console latency. This image is uninstalled. Physical
latency/jitter and report-loss comparison remain release qualification tasks.
