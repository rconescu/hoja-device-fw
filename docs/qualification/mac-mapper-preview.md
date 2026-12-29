# Mac USB mapping preview boundary

The official HHL app asks the mapper for a temporary output-mode preview while
editing a remap. The firmware already supports Switch, XInput, SNES, N64,
GameCube, Steam and three Wii preview modes (commands 8–13 and 17–19). The
existing Mac USB input monitor could stop while the USB session stayed active,
so relying on a disconnect to end preview was unsafe.

The library now accepts command 20 (`MAPPER_CMD_WEBUSB_END`). It calls the
existing volatile preview cleanup and confirms the command on the same WebUSB
session. No settings record or flash write occurs. The Mac app sends command
20 first as a capability probe, starts only a fitted preview mode after its
success reply, and sends command 20 again on normal stop, cancellation or
input-stream error. The C USB bridge admits only those temporary commands
through a separate allowlist. If cleanup cannot be confirmed, the app asks
the owner to disconnect USB before gameplay. The installed 1798534803 build
rejects command 20; the app then never sends a mode preview command and its
ordinary physical input monitor remains available.

During preview the raw report slots represent mapped outputs. The Mac page
labels them as output codes and pauses physical button highlights on the
controller image. Its analog-stick plot remains a physical before/after
deadzone view. This avoids presenting a remapped output as a physical press.

Offline evidence, 2026-12-29:

- Core protocol tests: all nine modes bracketed by END, old firmware rejects
  before a mode command, rejected mode reported. 3/3 pass.
- Bridge allowlist test rejects reset, SAVE_ALL, block writes, malformed
  packets and unsupported preview codes. 1/1 pass.
- Stateful Mac-client tests: confirmed stop after a normal monitor session,
  old-firmware refusal, stop after a stream failure, and explicit USB-disconnect
  guidance when stop fails. 4/4 pass.
- Default GCU-R4K RP2040 target build passed: application flash 433,484 B of
  956 KiB (44.28%); RAM 131,100 B of 256 KiB (50.01%). The built image was
  **not installed**.
- Complete Swift application suite before the final error-label refinement:
  45 Mac tests (5 opt-in physical skips), 228 core tests (1 skip), 10 shared UI
  tests, zero failures. Affected tests passed again after the refinement.
- The signed macOS app build passed. Physical GUI preview, input accuracy in
  each mode and gameplay coexistence remain unverified.

This capability is optional source firmware. It does not alter the currently
installed wake/reconnection baseline or authorize a firmware installation.
