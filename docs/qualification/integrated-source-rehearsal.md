# Integrated source rehearsal, not a deployment image

The initial device source at `33567dd` and library at `0725693` were built
twice in separate directories with Pico SDK 2.2.0 and
`SOURCE_DATE_EPOCH=1798503718`. This combines the existing power-on Switch 2
wake/reconnect route, USB enrollment, startup guard, automatic and manual host
selection, host/profile storage, RGB rules, turbo, face sequences and secure
BLE configuration. The pinned FLOSS Classic save/delete, LE save, SMP getter
and ATT MTU patches were enabled. Change Grip/Order shutdown and trace were
OFF; the Switch 1 radio backend is not implemented.

Both clean builds produced RP2040 UF2 SHA-256
`b597088a351d78d0e3878fda9ef2fe4271fe69bd99341bae5c489ad6d33a9bc5`
and BIN SHA-256
`c7dc9ad311cdbdb6c25ed1f8aacc75f15a08c1a48c37ed21b6fe8bf7039b5437`.
The linker reported 475,468 / 978,944 application flash bytes and
137,356 / 262,144 RAM bytes. The exact first build is retained under the
ignored `.git/gcu-v1-build/` tree; the temporary repeat build can be deleted
after hash comparison. No image was copied to an owner installation package
or the controller.

The compiled target's reconnect callback emulator passed 18 modeled cases.
The initial power-on wake linked emulator failed because its older fixture
omitted the now-required optional host policy and saved Switch pair pointer.
The corrected fixture supplies that state and tests both allowed and denied
host decisions. It passed 14 modeled cases against the combined image; its
13-case legacy option-off control passed against the previously qualified
flag-off image. The production wake source was unchanged. These tests execute
selected compiled RP2040 callbacks with modeled PMIC, radio, settings and
console behavior. They do not emulate a full boot, ESP32 RF, console response,
configuration persistence or physical power consumption.

This rehearsal establishes build integration, a memory budget and focused
callback behavior. It does **not** satisfy FW-01 private restoration, FW-02
Change Grip/Order event capture, FW-03 live host/profile/configuration
acceptance, FW-04 Switch 1 wake, or FW-05 physical release qualification.
The protected installed `1798360006 / 0xB005` pair is unchanged.

## Manufacturer application and optional-record coexistence

The pinned official HHL Gamepad Config source at `811c6e0` completed 27
browser-to-virtual-controller operations against the production WebUSB,
settings, calibration and flash-record handlers. This virtual build enabled
turbo, face sequences, RGB rules, host/profile handoff, saved-profile
snapshot/restore and the real mapper together. Before the HHL session, the
fixture wrote non-default RGB and turbo records and verified their readback.
The app then calibrated sticks, triggers and both IMUs, changed mappings and
profiles, restored a backup, rejected a torn save, and completed 64 saves
across record-pool wrap and process restart. A later focused rerun seeded two
synthetic Classic host bonds through production host-storage functions before
opening the official app. The versioned host header was read through the
production WebUSB handler. The complete 120-byte host record, including the
synthetic keys, and both optional RGB/turbo records read back byte-for-byte
unchanged after the app session and restarts. All 27 operations passed. The
command is:

```sh
GCU_VIRTUAL_TURBO=1 GCU_VIRTUAL_FACE_SEQUENCE=1 GCU_VIRTUAL_RGB=1 \
GCU_VIRTUAL_HOST_PROFILE=1 GCU_VIRTUAL_PROFILE_SNAPSHOT=1 \
GCU_VIRTUAL_PROFILE_RESTORE=1 GCU_VIRTUAL_MAPPER=1 \
sh tests/gcu-qualification/build-virtual.sh .git/qualification/integrated-virtual
node tests/gcu-qualification/official-virtual.mjs \
  .git/qualification/hhl-811c6e0 \
  .git/qualification/playwright/node_modules/playwright-core/index.mjs \
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' \
  .git/qualification/integrated-virtual --extension-retention
```

This executes production configuration handlers in a host process, not the
RP2040 target binary or a physical USB/Bluetooth link. It does not prove
live HHL recognition, secure BLE coexistence, radio timing, or private host
record restoration. Those gates remain open. The synthetic bonds in this test
are fixture data; no private identity or key was read into the virtual app.

The later V4 macro and programming-mode combination uses the same test with
`GCU_VIRTUAL_PROGRAMMING=1` added to the virtual build environment. The
virtual build includes the production recorder and turbo-edit handler when
those optional features are enabled. The pinned official app again passed all
27 operations; a non-default V4 sequence, RGB, turbo and synthetic host
records remained unchanged through the HHL save/restart workload. This is a
production-handler virtual test, not physical manufacturer-app acceptance.

## Installed wake behavior restored to the integrated source

A comparison with the exact installed `1798360006` repair patch exposed two
regressions in the canonical source: it still required the one-time
`mode_chosen` boot sample, and it never changed the early white RGB cue to
yellow after successful HCI advertising enable. A saved Switch wireless
startup could therefore skip wake, and the owner would lose the distinction
between native advertising and Classic reconnect. The canonical source now
admits the same saved-default startup as the installed repair, while retaining
the bond, matching-host, selected-host, battery and USB/recovery gates. It
requests yellow only after the advertising-enable command succeeds. White
remains the later reconnect cue. The radio source uses the already qualified
1,500 ms bridge HELLO bound.

The affected production hook and radio protocol tests passed with ASan/UBSan,
with early RGB both enabled and disabled. They check a missed A sample,
host/power exclusions, white-then-yellow order and no yellow on a rejected
advertising attempt. The compiled RP2040 power-on hook passed its linked
instruction test, including the saved-default case, with modeled external
devices; the compiled reconnect callbacks passed 18 cases. One updated build
and one fresh separate all-option build pinned `GCU_WAKE_WINDOW_MS=5000` to
match the installed
five-second behavior and produced the same UF2 SHA-256
`dc4b8a47de5b86e868cc6786483bbbf62a8e9722e700e20cc319134966a4ef54`
and BIN SHA-256
`262218e3105a863ceb79b5af0bdab8a732acc49a351198dc053ebc71138fa70d`.
The application used 475,780 / 978,944 flash and 137,356 / 262,144 RAM bytes.
The earlier 9,000 ms rehearsal image is superseded. The corrected image is
still an ignored **source-only test artifact**, not an approved installation
package. Actual yellow LED timing, RF transmission, Switch wake and HHL
coexistence require physical validation on a reviewed release image.
