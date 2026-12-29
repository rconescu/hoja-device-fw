# Integrated source rehearsal, not a deployment image

The current device source at `33567dd` and library at `0725693` were built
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
across record-pool wrap and process restart. Both optional records read back
byte-for-byte unchanged afterward. The command is:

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
record restoration. Those gates remain open.
