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
  `0f08dd5a95fa0014f1e9a6397e8cc8ba6c9099eb` and executable SHA-256
  `8bd577a447538483b44e1e8f61ec6688afa7226280966d44f0bd57575bd8431a`.
  Its signature and bundle identity were verified after installation. The
  earlier installed app and app archives were removed before building; build
  scratch was removed afterward. The Mac source includes a guarded first-V5
  migration editor, but this 4810 firmware image keeps V5 mutation disabled.

## Offline qualification

- The exact UF2 and ELF passed the linked power-on wake safety-gate model and
  28 compiled reconnect/Grip callback scenarios. These models stub the radio,
  PMIC and console; they do not prove physical wake or menu behavior.
- The [production wake bridge contract](../../tests/gcu-qualification/native-wake/test_wake_radio_contract.py)
  passed under ASan/UBSan at both the historical five-second window and the
  packaged 4810 nine-second window. Each run covers two consecutive native
  advertising sessions, the bounded window, HCI command order, and a rejected
  advertising enable followed by successful retry. The harness models HLINK
  and time; it does not execute the ESP32 radio or reproduce a console sleep
  cycle. A test-only single-yellow-cue assumption was corrected for repetition;
  production firmware code was unchanged.
- [Recompiling the two exact 4810 wake sources](../../tests/gcu-qualification/native-wake/check_target_stack.py)
  with the recorded Cortex-M0+
  `-O3` target flags and `-fstack-usage` yielded 224 B for the power-on hook,
  168 B for the native radio wake routine, 80 B for its HCI command helper and
  64 B for its exchange helper. The conservative sum of every reported frame
  in those two files was 704 B against a 1,024 B source-path gate. A negative
  control with the wake build flag disabled was rejected. This is a local
  compiler-frame bound, not a whole-core runtime stack high-water measurement.
- The actual pinned HHL configuration application passed 27 operations against
  a stateful virtual controller using production configuration handlers,
  including calibration, settings saves, optional record retention and power
  loss. The initial virtual link failed because it omitted the production V5
  prefix decoder. After matching the target source list, the same workload
  passed without changing firmware behavior or weakening assertions.
- The Mac Swift suite passed 364 tests after the V5 migration probe and editor
  integration. The release-preflight Python suite passed all 228 tests with
  the exact 4810 package and the separate legacy closed-case package selected;
  no owner-local tests were skipped. The record-pool suite passed ASan/UBSan,
  including first host-record
  creation, torn writes and a schema-9 rollback simulation. The exact planner
  accepts only RP2040-only first-host introduction; radio changes, host-record
  rollback, reinstall and undersized record schemas remain blocked.
- A first-host-record transition now runs through the production pair state
  machine and HOJA application-write codec on simulated flash. It checks the
  receipt, exact app bytes, unchanged bootloader/private top and target reboot.
  A prewrite receipt failure reports the correct recovery stage. This does
  not model a valid-looking application that hangs after a real power loss.

## Remaining gates

The owner-local `Leviathan-Physical-Candidate-1798534810-v5ui` and
`Leviathan-Integrated-Plan-1798534810-readonly-v5ui-2` packages contain the exact
images and signed app. Their `SHA256SUMS` hashes are respectively
`b134249b6a2f36b3137bdead28de97805c01108cb403487060470ad9475d320d` and
`815be6d03a22d4005eb397b1b47f90476a14bf514733532e311de1d6caa7936b`.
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
