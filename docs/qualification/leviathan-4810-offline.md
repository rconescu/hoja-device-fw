# Leviathan 1798534810 offline candidate — 2026-12-30

The installed controller remains RP2040 `1798534805` / ESP32 `0xB005` as last
verified. No controller flash, pairing, calibration or settings write was made
for this candidate. The owner has deferred further console testing until a
consolidated release session.

## Exact source and images

- Device build source: `7f80d451756584ef94b9f6ccf3ea93450b2db918`.
  RP2040 library: `e3ce3264900965575c1d9073252d39d8c25f1c89`.
  Pinned ESP32 image: `0xB005`, SHA-256
  `cc60e2b51cb346a74ec716528953878718b190a28862e9ad157172919550e790`.
- Two external clean builds with `SOURCE_DATE_EPOCH=1798534810`, the pinned
  Pico SDK 2.2.0 and reviewed FLOSS patches produced identical RP2040 BIN
  SHA-256 `a0f719009bf1e0fb6f340a84050bccacbf57ac20378f5f04906e949842dab183`
  and UF2 SHA-256
  `e89edca76a42a67a289039a023ed88cfc0b337a2e87ad5619165493dde7ab82e`.
  Linked FLASH is 497,988 / 978,944 bytes and primary RAM is 137,684 /
  262,144 bytes. These are linked amounts, not runtime high-water measurements.
- The all-option profile retains Power-only Switch 2 wake, early RGB, guarded
  Change Grip shutdown, profiles, host management, manufacturer configuration,
  output RGB, automation and power options. Experimental V5 macro editing is
  disabled; the V4 runtime can read the bounded legacy prefix of a later V5
  record without writing it. The V5 link dependency is intentional. The
  production virtual-controller build was corrected to include that source.
- The signed Mac app at `/Applications/Leviathan.app` has source receipt
  `7f80d451756584ef94b9f6ccf3ea93450b2db918` and executable SHA-256
  `06d873a2a9d5819bab8ab015d562bb6c6664b316c00f6d67230b34b13a8cbcf9`.
  Its signature and bundle identity were verified after installation. The
  older installed app and two old package app archives were removed before the
  build; build scratch was removed afterward. Only the current installed app
  remains outside the release package.

## Offline qualification

- The exact UF2 and ELF passed the linked power-on wake safety-gate model and
  28 compiled reconnect/Grip callback scenarios. These models stub the radio,
  PMIC and console; they do not prove physical wake or menu behavior.
- The actual pinned HHL configuration application passed 27 operations against
  a stateful virtual controller using production configuration handlers,
  including calibration, settings saves, optional record retention and power
  loss. The initial virtual link failed because it omitted the production V5
  prefix decoder. After matching the target source list, the same workload
  passed without changing firmware behavior or weakening assertions.
- The release-preflight Python suite passed 226 tests with five owner-local
  skips. The record-pool suite passed ASan/UBSan, including first host-record
  creation, torn writes and a schema-9 rollback simulation. The exact planner
  accepts only RP2040-only first-host introduction; radio changes, host-record
  rollback, reinstall and undersized record schemas remain blocked.

## Remaining gates

The owner-local `Leviathan-Physical-Candidate-1798534810` and
`Leviathan-Integrated-Plan-1798534810-readonly` packages contain the exact
images and signed app. Their `SHA256SUMS` hashes are respectively
`89c682427c65d9700578faf5fcc804e36dd89721cfdb903b1a1fc4a8f74a5063` and
`99cc5d2e3a66070ee43b913e17a8a51fe61c8e22a86fe6688c761d87da6f9182`.
The packaged `Installer.command` verified all package checksums and produced
the expected RP2040-only 4805-to-4810 plan without accessing the controller.
The exact `GuidedUpdate.command` also verified the package and recovery kit,
and stopped after the read-only plan even when `UPDATE` was supplied. Unified
execution remains disabled; these artifacts are not an installation route.
A fresh, matching ROM top-area backup
must prove that no host record exists before any RP2040 write; the historical
private backup is insufficient. A nonbooting application may still require
the independently verified hardware BOOTSEL path. Full private-area restore,
target-only automation downgrade and physical boot are not established by
these simulations.

One coordinated console session must test repeated Power-only Switch 2 wake,
screen wake followed by automatic gameplay, Change Grip/Order shutdown,
ordinary sleep, battery/charging, profiles, input/RGB/automation, manufacturer
configuration and supported wired/wireless modes. Switch 1 wake and legacy
console acceptance remain separate outstanding Goal requirements. Do not
describe this source candidate as a physically qualified release.
