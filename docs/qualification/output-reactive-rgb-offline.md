# Output-reactive RGB: offline qualification

Status: source-only opt-in increment. The installed `1798534805 / 0xB005`
pair and all private settings are unchanged. This is not a deployment image.
The library implementation is committed as `c05c6a1`, with the dongle
link-slot extension at `ca200c2` and opt-in NES/SNES PIO capture at
`ed3cece`, on the personal `gcu-v1-enhancements` branch.

The GCU-R4K board defines six fitted LED groups: left stick (four pixels),
A, B, X, Y, and Power. The output overlay touches only the first five;
the Power/status LED remains reserved for connection, battery and faults.
The D-pad, C-stick and triggers have no independent LED groups in the board
definition, so output feedback cannot light those controls independently.

`HOJA_GCU_R4K_OUTPUT_RGB` is OFF by default. With it ON, generated output
reports stage the mapped logical A/B/X/Y/left-stick state after the existing
profile mapper and optional turbo/face-sequence processing. Successful USB
and Classic FLOSS report queue admission publishes the state. The FLOSS
dongle path publishes only a built gameplay report accepted into its link
slot, not a report displaced by configuration traffic. GameCube and N64
Joybus publish the actual snapshot queued on a console poll. Identical
reports do not create another press edge; release and later re-press do.
The renderer adds 5–25% to the manufacturer's post-brightness RGB frame and
fades over 50–500 ms. It uses integer arithmetic and runs in the RGB task,
not the input scan or report construction task. It does not synthesize light
for a channel configured at zero, nor can it brighten an already saturated
channel. Charging, low battery, idle, shutdown and Auto hold frames suppress
the effect; pending edges are discarded rather than replayed after a status
indication. The optional RGB rule engine's pairing, update, fault, standby
and configured low-battery threshold also take priority. A disconnected
transport cannot render it.

A source review found that suppressed priority frames discarded new press
edges but retained the previous fade level. The optional renderer now clears
that level when charging, battery warning, pairing, update, fault, standby,
idle, shutdown or hold owns the LEDs. A quick return to gameplay therefore
starts at the configured resting color instead of replaying a stale boost.
The host render regression covers a suppressed release followed by a new
frame; physical LED behavior remains unverified. The focused
`test-output-rgb.sh` sanitizer and dongle suite passed. A source build with
`GCU_OUTPUT_RGB=ON`, `GCU_RGB_RULES=ON` and epoch `1798534807` passed the
closed-case symbol and static resource gates: 441,084 / 978,944 B application
FLASH, 131,388 / 262,144 B linked RAM and both 2,048 B scratch stacks.
That isolated build did not enable the full option set or install an image.

The extension occupies nine previously reserved bytes of the manufacturer's
256-byte RGB block (`GOR1`, enabled, boost, release time, XOR). Missing,
corrupt or foreign bytes fail closed. The optional capability marker in the
static device block lets the Mac app hide this editor on installed/stock
firmware. The Mac editor uses the existing guarded private backup, two-read
preflight, block write, save acknowledgment and two-read verification path.
The pinned official HHL app at `811c6e0` edits the existing named RGB fields
on a buffer-backed struct; its RGB setters do not target the reserved area.
This is source-level coexistence evidence, not a physical HHL round trip.

## Qualification performed

- A current `GCU_RECONNECT_GRACE=ON`, `GCU_RGB_RULES=ON` RP2040 target
  build at epoch `1798534808` passed 12 compiled-callback emulation cases.
  The emulator executes the linked RGB context setter and reader and the
  production Bluetooth disconnect callback; each session close clears a
  simulated Switch 2 lighting context. Run
  `rp2040-switch-reconnect.mjs` against that build with `--rgb-context` to
  require the RGB symbols rather than silently skipping this assertion.
  The focused build used 439,756 / 978,944 B application FLASH and
  131,376 / 262,144 B linked RAM. This covers callback wiring, not real LED
  output, radio behavior or the complete full-option build.
- The same assertion passed 20 linked-callback cases in the current
  full-option `1798534808` source profile, including guarded host routing,
  suspend and stale-link variants. Its BIN SHA-256 remains
  `dcfa9696ea9a66dc8b9b05d733515c01f0e9d49990cd613e01747d9e72614ab8`,
  matching the prior reproducible source rehearsal; the link map remains
  496,652 B FLASH / 139,752 B primary RAM. A legacy binary without RGB
  rules still passed its existing 18 cases, while `--rgb-context` correctly
  rejected that binary. The new test adds no firmware code or controller write.
- A second compiled-target callback test runs the production Bluetooth task
  on the same full-option image. With modeled radio fault and pairing events,
  it confirms the RGB fault and pairing context bits appear, then clear after
  the three-second fault window and pairing exit. The stack bring-up is
  intercepted below the task; no ESP32 instruction execution or RF exchange
  is modeled. Run `rp2040-rgb-radio-events.mjs` with the rp2040js module,
  boot ROM, matching UF2 and ELF, in that order. It passed on the exact
  full-option 4808 source image.
- The source-extracted production HID connection callback ran against the
  patched FLOSS simulator and real console-host matcher in seven focused
  cases. It routes an explicitly confirmed exact Switch 2 bond to both its
  saved profile and Switch 2 RGB context, a confirmed secondary Switch 1
  bond to the Switch 1 context, and a changed legacy key to unknown with no
  host profile. This validates the HAL event wiring with simulated bonds;
  actual Switch identity and LED behavior still require physical tests.

- Host ASan/UBSan state and render tests: valid/invalid record, staged versus
  accepted output, repeated-report deduplication, release/re-press, dropped
  generation, two-core acceptance, disconnect, fade, zero channel and Power
  LED exclusion.
- A combined production turbo/face-sequence test applies their actual output
  engines, then admits the generated logical face reports to the lighting
  state. It confirms repeated identical reports do not create new edges,
  remapped logical B lights B, turbo release/re-press relights A, and each
  bounded macro step lights B or X only while that output is active. This is
  host integration, not a physical LED timing or current measurement.
- Host ThreadSanitizer build/run of the state test and manufacturer RGB ABI
  layout check. A 20,000-report producer ran against concurrent reads under
  ThreadSanitizer without a reported data race.
- Mac guarded edit tests cover capability rejection, foreign/corrupt record,
  bounds, untouched bytes, the guarded restore state machine and archive
  reload after simulated persistence. This does not exercise a physical USB
  write or the official HHL browser application.
  Full Swift test suites pass. The macOS release app bundle builds and its
  signature verifies.
- RP2040 opt-in and feature-disabled builds link with the same source and
  flags, differing only in `GCU_OUTPUT_RGB`. With RGB rules disabled, the
  feature-off build uses 440,652 B FLASH / 132,944 B RAM; the feature-on
  build uses 443,012 B FLASH / 132,976 B RAM. The measured link-time cost is
  2,360 B FLASH and 32 B static RAM. With both optional RGB systems on, the
  target uses 447,196 B FLASH / 133,228 B RAM. Dynamic heap, RGB current
  and physical input timing were not measured.
  Two independent opt-in builds with `SOURCE_DATE_EPOCH=1798534806` produced
  the same UF2 SHA-256
  `417445adc8d1e4fcebaaebb9a66819cd4e547946f4f6470fd0f1e092620b5472`
  and BIN SHA-256
  `0eca295ad8da0a44e6f544d55e0dd8d1ee48980530fba8363c5fdb23317c33e0`.
  These source-test artifacts have not been packaged or approved for flashing.
- The pinned HHL `rgbConfig_s` buffer-backed setter was executed locally with
  synthetic `GOR1` reserved bytes. Changing mode and brightness retained
  those bytes. No live manufacturer app save was performed.

## Open qualification

- The acceptance point is a local transport queue or Joybus PIO reply, not an
  RF acknowledgment or proof that a console acted on the input.
- Opt-in NES/SNES source now samples the PIO data state machine's X register
  at the latch interrupt. X holds the exact word loaded for that reply even
  when the CPU's next-word buffer has changed or the FIFO was empty. One
  unused padding bit tags the packed SNES word; the effect accepts only a
  full 16-clock SNES or 8-clock NES read. Host ASan/UBSan tests cover both
  layouts and partial polls; the output-enabled and output-disabled target
  builds link. Physical PIO timing, console electrical behavior and light
  response remain unqualified. The two extra PIO exec instructions and RX
  word read occur only with the output-RGB flag enabled; measure latch-to-
  first-bit timing before including this mode in a release.
  The integrated source build with `GCU_OUTPUT_RGB`, `GCU_PROGRAMMING_MODE`,
  `GCU_TURBO`, `GCU_FACE_SEQUENCE` and `GCU_STARTUP_PROFILES` enabled, with
  other optional flags disabled, links at `SOURCE_DATE_EPOCH=1798534806`.
  Its BIN SHA-256 is
  `c6125387ec7a1cf2ea7ed25de133ff7ddc33b8c1c6089554142e61bf8c32978f`.
  This is an offline test image, not the final release package.
- The production dongle link-slot tick now runs in a host test extracted from
  `bluetooth_hal_floss.c` under ASan/UBSan. It confirms that accepted gameplay
  reports advance output lighting, a busy link does not, a configuration-app
  slot does not light a dropped prebuilt report, and the following slot builds
  a fresh report. The fake peer now accepts the production report bytes and
  compares its received state with the real `output_rgb_state.c` admission
  and logical press edges. Repeated reports create no new edge, and a busy
  slot leaves both the peer and RGB state unchanged. Existing production
  dongle configuration-session and RGB host suites also pass. This models
  local link-slot delivery; actual radio delivery and RF timing remain
  unqualified.
- Physical LED diffusion and current, turbo/macro pulse visibility, gameplay
  latency/jitter, HHL coexistence and profile-save persistence require a
  separately authorized installation and supervised test. Do not infer those
  results from host tests or a target build.
- The source-only native Switch 2 BLE path belongs to a different radio
  backend and is not enabled on this original ESP32 bridge build.
