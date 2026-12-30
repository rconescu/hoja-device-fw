# GCU-R4K full optional-source integration rehearsal

On 2026-12-30, two independent RP2040 builds from device source
`bf1fc53f` and library source `ed3cece` linked with the currently developed
host, profile, RGB, automation, secure configuration and power-on wake flags.
The pinned FLOSS base was `02cd2e3a` with the five reviewed durability,
configuration and MTU patches; Pico SDK was `a1438dff` (2.2.0).

Reproduce with `PICO_SDK_PATH` pointing to the initialized SDK and
`SOURCE_DATE_EPOCH=1798534806`, using `scripts/build-gcu-v1.sh` and these
environment overrides (each flag `ON` unless shown as `1`):

```text
GCU_RECONNECT_GRACE GCU_NS2_USB_ENROLL GCU_POWERON_WAKE
GCU_RGB_RULES GCU_OUTPUT_RGB GCU_PROGRAMMING_MODE GCU_RGB_TELEMETRY
GCU_HOST_CONFIG GCU_HOST_FORGET_SYNC GCU_HOST_CAPTURE GCU_HOST_CONTROL
GCU_HOST_SLOT_GUARD GCU_HOST_MANUAL GCU_HOST_AUTO GCU_HOST_PROFILE
GCU_PROFILE_SNAPSHOT GCU_PROFILE_RESTORE GCU_STARTUP_PROFILES
GCU_TURBO GCU_FACE_SEQUENCE GCU_STARTUP_GUARD
GCU_FLOSS_BOND_DURABILITY=1 GCU_FLOSS_CLASSIC_DELETE_DURABILITY=1
GCU_FLOSS_LE_BOND_DURABILITY=1 GCU_FLOSS_SMP_CONFIG_GETTER=1
GCU_FLOSS_ATT_MTU_GUARD=1 GCU_SECURE_BLE_CONFIG=1
```

Each build used a distinct `GCU_BUILD_DIR`; both passed the closed-case
recovery-symbol check. The BIN is 491,164 bytes, SHA-256
`0f3945adaf1e040fbd8885ed1f676e1241ce86a79e3dccc74cd1b60070574274`.
The UF2 is 982,528 bytes, SHA-256
`0b70226b8643e0b8bd5c4eb7d9ffa60232f0ab99ff0b5cea8e2190462420f35f`.
The hashes matched across both builds.

The linker reported 491,164 / 978,944 bytes available application FLASH
(50.17%) and 137,644 / 262,144 bytes primary RAM (52.51%). Primary RAM
includes 14,032 bytes `.data`, 121,260 bytes `.bss`, 2,048 bytes reserved
heap and other small sections. The two 2,048-byte scratch stacks occupy
separate scratch-bank regions. These values do not measure runtime
heap/stack high-water, CPU load, radio queue depth or physical latency.

This is an **offline source integration image**, not an installation candidate.
Several flags remain unqualified on hardware, including host-record migration,
secure BLE, PIO RGB timing, on-controller editing and startup recovery. The
`hosts-v1` installer transition is blocked, and the installed
`1798534805 / 0xB005` pair was not changed. Switch 2 repeated wake and
Change Grip/Order defects still need the coordinated physical trace.

The installed diagnostic's Grip trace/visual option was then included in a
second two-directory rehearsal (`GCU_GRIP_TRACE=ON`, `GCU_GRIP_VISUAL=ON`;
all other flags as above). It linked at 494,812 B FLASH and 139,740 B primary
RAM, an increase of 3,648 B FLASH and 2,096 B RAM over the untraced build.
Its BIN is 494,812 bytes, SHA-256
`3d2cec1e8aaad5285ced0654a9c33b8930aa03f4c9b8322c631f4b933c577278`;
its UF2 is 989,696 bytes, SHA-256
`b5ca5c0c20ba9f1b9957b1f4aa59d12b190c6ad8c73c021954441a3e19915552`.
Both hashes matched across two independent build directories. This proves
source co-linking, not the trace's physical capture or the wake/Grip fix.

## Current source continuation

After the optional cross-mode face-sequence, shoulder programming and
original-baseband power-command changes, device source
`f7fe03602b557e216aa7f4672ab2abecd16d9328` and library source
`2ecbbdd940d749523d81c397ac0517676e16c749` were built with the same
flag set above, plus `GCU_GRIP_TRACE=ON`, `GCU_GRIP_VISUAL=ON` and
`GCU_DISCONNECT_TIMEOUT=ON`. The closed-case recovery-symbol check passed.
The BIN is 496,468 B, SHA-256
`5abb14d1808f75602f1d3f66b934ea7af6c3fd8b612e8f1bef5293cef557fc2a`;
the UF2 SHA-256 is
`e194e621d97fce3374bdfb82f8cea7a5605eb0ac7c8ba2bd8997127378c9fd2e`.
Linked primary RAM is 139,748 B. The BIN and UF2 digests match the two
independent full-option builds already recorded with the shoulder-programming
increment; this repeat checked the exact diagnostic flag selection. The
image remains an uninstalled source rehearsal, not a release candidate.

The post-brand source at device revision `221b113d74916dfd1742a7f637f02caff1e1cb89`
and library revision `2ecbbdd940d749523d81c397ac0517676e16c749` was
rebuilt with this same full-option profile on 2026-12-30. Its BIN again hashed
`5abb14d1808f75602f1d3f66b934ea7af6c3fd8b612e8f1bef5293cef557fc2a`
and linked at 496,468 B FLASH / 139,748 B primary RAM. The identity-bearing
version `1798534806` alone is insufficient to distinguish this image from a
default-feature build. `scripts/package-leviathan-candidate.py` now requires
the corresponding CMake cache and an explicit `integrated-rehearsal` profile;
the package manifest records the feature flags and 9,000 ms wake window.
The packaging commit is identified separately from the RP2040 build commit;
only documentation, tests and the packager may change between those commits.
These source and link checks are not physical qualification.
Compared with the installed 4805 diagnostic's link map (444,396 B FLASH,
135,044 B RAM), this all-option source costs 52,072 B FLASH and 4,704 B
linked primary RAM. This is a link-time comparison, not a measured runtime
CPU, heap, stack, power or input-latency result.

The pinned official HHL configuration application completed 27 virtual
production-handler operations with this optional feature set, including
64 saves, calibration and retention of optional records across reboot.
The Mac workspace offscreen render suite passed 5/5 and its 1180-pixel,
minimum-width and dark appearance images were reviewed. Those checks do not
qualify physical GUI operation, radio timing, private top-area restoration,
Switch 2 wake or Change Grip/Order.

## Current 4807 source rehearsal

With the versioned BA/2 Capture + Power profile selector and corresponding Mac
editor, device source `e95eaf0c054f2d3f273aeeec8ddff2eba9358eec` and
library source `e4c21efc65689597b457db84b3f7c9672753b6b8` built twice in
independent directories using the same full-option flags as the 4806
continuation and `SOURCE_DATE_EPOCH=1798534807`. Both builds produced a
496,796 B BIN with SHA-256
`fb251b52a434151329b1662ea6d10905fdb0efb8ba269e5ea97395c56b14768f`
and a UF2 with SHA-256
`b41fcd5c7ad322503e692dca7647c44ca7e1a0023bb15c49a9e210bb73cbf0e7`.
The linker reports 139,752 B primary RAM. Relative to the 4806 source
rehearsal, this adds 328 B application FLASH and 4 B linked primary RAM.
Neither value establishes runtime stack, CPU, radio or latency headroom.

The owner-local `Leviathan-Integrated-Source-Rehearsal-1798534807` package
contains the exact RP2040 BIN/UF2, pinned ESP32 0xB005 bridge and signed Mac
application. `SHA256SUMS` verifies all six package files, the app ZIP passes
archive validation, and the manifest records `integrated-rehearsal`, 25
enabled feature switches, three disabled experiments, 9,000 ms wake window,
source revisions and the explicit **not authorized for installation** status.
The previous 4806 package is retained as an earlier offline checkpoint. No
physical firmware or settings were changed. The Switch 2 wake/Grip evidence,
private `hosts-v1` recovery, all-option hardware acceptance and runtime
resource measurements remain open.

## RGB priority correction continuation

Device source `7646828d` and library source `8e71f43` clear the optional
output-reactive RGB fade while charging, battery, pairing, update, fault,
standby, idle, shutdown or hold indications have priority. Two independent
full-option builds at `SOURCE_DATE_EPOCH=1798534807` produced identical
BIN SHA-256 `2ef339dd1a54dc8cf38ce66736008d8e31f18e293c619b1cf582861b44172921`
and UF2 SHA-256 `e98d1762dbc58b0226e16107cc50086dce084b52ea4edaefb9a0ae23f7f47ebd`.
The image uses 496,836 / 978,944 B application FLASH and 139,752 / 262,144 B
linked RAM; both separate scratch stacks are 2,048 B. The focused output RGB
host sanitizer suite and recovery-symbol/resource gates pass. These builds
are source rehearsals. The installed 4805/0xB005 pair and earlier packaged
4807 rehearsal were not changed; neither old nor new source rehearsal is
approved for installation.

The owner-local `Leviathan-Integrated-Source-Rehearsal-1798534807-rgb-priority`
package contains this exact BIN/UF2, the pinned ESP32 `0xB005` image and the
unchanged signed Mac application. All six `SHA256SUMS` entries and the app ZIP
integrity check pass. Its manifest identifies source revisions, enabled
features, wake window and the explicit no-installation status. The separate
standalone recovery kit is unchanged.
