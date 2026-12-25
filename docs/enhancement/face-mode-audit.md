# Optional face automation by report mode

The optional turbo and face-sequence engines edit mapped output slots 0–3. Those slots are defined by the firmware's `mapper_*_code_t` enums and consumed by each mode's report encoder. A previously compiled opt-in image could therefore alter Wii and N64 controls with an A/B/X/Y style sequence. No such image is installed on the owner's controller. The default build flags remain off.

| Report format | Slots 0–3 | Optional automation |
| --- | --- | --- |
| Switch Pro | A, B, X, Y | Enabled |
| GameCube and Slippi | A, B, X, Y | Enabled |
| SNES | A, B, X, Y | Enabled |
| XInput | A, B, X, Y | Enabled |
| SInput | South, East, West, North | Enabled |
| N64 | A, B, C-up, C-down | Disabled |
| Wii | Remote A, B, 1, 2; Classic face outputs are at later indices | Disabled |

The production mapper now computes an allow flag from the active report format, connection state and manufacturer pairing/shipping/tournament chord state. Both optional engines receive the same flag and pass through physical mapped input when it is false. Compile-time assertions protect the first-four layout of the enabled formats against enum changes. This leaves ordinary report serialization and all disabled-build paths unchanged. Configured sequences remain stored across a mode change, but do not play in Wii or N64.

The combined opt-in RP2040 target built twice in separate directories with `SOURCE_DATE_EPOCH=1798120024` and the same flags: `GCU_RECONNECT_GRACE`, `GCU_NS2_USB_ENROLL`, `GCU_POWERON_WAKE`, `GCU_WAKE_EARLY_RGB`, `GCU_RGB_RULES`, `GCU_HOST_CONFIG`, `GCU_HOST_FORGET_SYNC`, `GCU_HOST_CAPTURE`, `GCU_HOST_CONTROL`, `GCU_HOST_SLOT_GUARD`, `GCU_HOST_MANUAL`, `GCU_HOST_AUTO`, `GCU_TURBO` and `GCU_FACE_SEQUENCE` all `ON`. Both produced UF2 SHA-256 `1d007fb882ead4776a1b014bfc3d0ed14798c7f8c9dd0d77912ee30af75ce986`. The ELF contains 458,048 bytes of text and 119,672 bytes of BSS. These are build and source-level findings; mode-specific controller reports and physical gameplay have not been exercised. The resulting image is experimental and is not the installed `1798120004` firmware.

The production allow policy is now in `face_automation_policy.c` and is called
by the mapper. A sanitizer-backed host test runs the same policy with the
production turbo and sequence engines for every declared report format. It
checks enabled face output in the six compatible formats, pass-through in Wii
and N64, and pass-through in invalid/undefined formats. HOME remains unchanged.
Two isolated combined RP2040 builds with `SOURCE_DATE_EPOCH=1798120025`
produced identical UF2 SHA-256
`4e026def4fe02bb6b964501adef54bf7ac274e5812fbcaa35f8dad22a6816ed3`.
The ELF uses 454,140 bytes of flash and 133,792 bytes of RAM. This qualifies
the policy and engines offline, but does not exercise full controller report
serialization or physical timing.

A separate sanitizer-backed harness now exercises the production SNES,
GameCube, Slippi and XInput report generators after the optional engines. It verifies
the serialized face fields and an unrelated button in each mode, including
SNES's active-low format. See [report serializer tests](report-serializer-tests.md).
The four tests pass. Two subsequent isolated combined target builds with
`SOURCE_DATE_EPOCH=1798120025` produced identical UF2 SHA-256
`553ab753a689d95cdd8803973921f856d4c82d1fe4a2c4596fead0fccc3917f6`.
The ELF uses 454,140 bytes of flash and 133,792 bytes of RAM. The other report
encoders and physical timing remain to be qualified.
