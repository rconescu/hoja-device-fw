# Scheduler task registration capacity

The production scheduler has eight slots per task class. In the prior library
revision `041e9a9`, registering a ninth required or motion task silently
dropped the task from its run list but still allocated a required-completion
bit. No run could set that bit, so `tasks_get_required_done()` stayed false
and a transport waiting for fresh input could stall indefinitely. The current
GCU task registration uses fewer than eight slots in each class; this is a
future-integration reliability defect, not an observed controller failure.

The scheduler now allocates a required-completion bit only after the task
enters its bounded run list. `sh
tests/gcu-qualification/test-task-registration-capacity.sh` runs the same
ASan/UBSan fixture against the prior and current production scheduler. The
prior source reproduced the blocked-ready state for both required and motion
overflow; the corrected source kept readiness attainable after eight tasks
ran. The test does not claim that the ninth task executes. Registration
capacity must be reviewed when adding new tasks.

`test-task-signal-claim.sh` passed its old/new interrupt-race controls.
`bench-profile-handoff.sh` retained the modeled queue-to-profile-task
distribution of 1,237 / 16,236 / 28,243 / 28,249 / 28,249 microseconds
(min/median/p95/p99/max). `bench-scheduler.sh` passed all five synthetic
intervals with zero skipped slots in the current source. This fix changes no
normal task schedule or measured latency for the present task counts.

A source-only RP2040 build with `GCU_POWERON_WAKE=ON`,
`GCU_NS2_USB_ENROLL=ON`, `GCU_RECONNECT_GRACE=ON` and grip shutdown OFF
linked at 439,908 / 978,944 flash bytes and 132,940 / 262,144 RAM bytes.
The UF2 SHA-256 was
`91c4d198dd5459da72bde88233312b91e95f581e2b34d50cc32b1bd34fec5aae`
at `SOURCE_DATE_EPOCH=1798412812` with the pinned local Pico SDK. The
temporary 125 MB build tree was removed after recording the result. This
image is a compile artifact, not an installation candidate; no controller
firmware or settings were changed. Real report scheduling and radio behavior
remain physical qualification items.

After the library commit, a second source-only target build enabled the
power-on wake, host routing/profile, RGB, turbo, face sequence, saved-profile
and authenticated BLE options with their pinned FLOSS durability and ATT
patches. `GCU_GRIP_SHUTDOWN` remained OFF. The GCU 1 image linked with
478,800 text bytes and 123,236 BSS bytes; UF2 SHA-256 was
`42822284a1eab04f7fa9c00764ae2b9f948ce36a29d7a463b76b7b9536fdfb9d`
at `SOURCE_DATE_EPOCH=1798412812`. This checks integration and target
resource fit only. The temporary 150 MB build tree was removed after its
hash and enabled flags were recorded. It was not packaged or installed.
