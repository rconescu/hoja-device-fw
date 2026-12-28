# Pinned FLOSS Classic bond durability patch

`0006-grip-channel-trace.patch` is a separate callback for owned HID channel
closures. `GCU_GRIP_TRACE=ON` or the isolated `GCU_GRIP_SHUTDOWN=ON` candidate
applies it to an isolated copy of the pinned FLOSS source; the ordinary build
does not apply it. The callback
reports control versus interrupt, whether local teardown had begun, and the
ACL handle. It records no host address or pairing material. See
[Change Grip/Order qualification](../../docs/qualification/change-grip-order.md).

The installed controller and the source dependency in `library/HOJA-LIB-RP2040/external/floss` are unchanged. The patch targets FLOSS commit `02cd2e3a9a93a3ae9c731c7627510ad70e322efb`. `GCU_FLOSS_BOND_DURABILITY=1 sh scripts/build-gcu-v1.sh` copies the pinned library to an isolated build directory, verifies this patch's hash, applies it there, and links the patched FLOSS sources into an opt-in GCU image. The ordinary build remains unchanged. The opt-in image is not installed or approved for deployment.

`0001-classic-bond-durability.patch` verifies the stored Classic record after a write, reconciles RAM after failure, returns an error from `floss_gap_bond_add()`, and emits a failed rather than successful durable-pairing event when a live pairing's store write fails. If a replacement fails, its old key remains in flash for reboot recovery but is hidden from this boot's bond lookup and host selection. A later failed reuse of its slot cannot expose that stale key. Its deterministic test HAL injects a rejected write and a completed write followed by an I/O error. The unmodified dependency returned `FLOSS_OK` on a rejected write; the patched focused and full nonperformance suites pass.

Reproduce from a clean local checkout with `sh scripts/test-floss-bond-patch.sh`. The script checks the pinned source revision, applies the patch only to a disposable local clone, runs 11 nonperformance FLOSS suites, five GCU host-sweep cases, and five tests that compile the complete production GAP/HID connection callback bodies against FLOSS virtual flash and the production host matcher. The patch SHA-256 is `95ca12bf8138e60de0df2520784a971c1469f4f81f80677d0b37cdfe984daa05`. One callback test exposed an HHL host-address overwrite after an undurable pair in the opt-in host-slot guard; the personal library fork now requires a durable bond before changing any HHL Classic host address. Replaying the previous HAL callback body as a negative control fails this test at the expected configuration write.

At `SOURCE_DATE_EPOCH=1798250800`, two integrated opt-in RP2040 builds from separate directories produced the same UF2 SHA-256 `e06fbf4b023b4fc791f2f87aaddadea0b6b51671b4ee7552077bba04e2b99c40` and BIN SHA-256 `2050a93f089b757f336b6c8ae9c5d0ac9ee469fa0ecda4493c77dbdf78934f63` (460,804 B flash, 136,876 B RAM). The corresponding all-option patch-off build also compiled (UF2 SHA-256 `92b7b340a3377008aaf48e6e06e249273aa5b2572e1ade0bf52f0e5af4e74a86`); it differs from the earlier `c0365cd6...` build because the guarded HAL source was corrected. These are source-only build artifacts, not deployment images.

This patch handles Classic save and touch, not the LE SMP bond cache or unsuccessful Classic deletion. The callback harness compiles the full production GAP and HID connection callback bodies with observable Pico/application shims; it does not execute the HAL scheduler, real RP2040, or ESP32 radio. FLOSS virtual-flash restart, production virtual-flash token/rollback, and callback identity tests passed. Physical bond persistence, controller reboot, radio timing, and flash power loss remain unverified. It does not make the installed `0xB005` radio image or `1798120004` RP2040 firmware different. Deployment still requires profile/configuration regression, exact package recovery and physical validation.

## Optional LE SMP bond durability extension

`0002-le-bond-durability.patch` applies **after** the Classic patch, only when
both `GCU_FLOSS_BOND_DURABILITY=1` and `GCU_FLOSS_LE_BOND_DURABILITY=1` are set.
The original Classic-only flag retains its earlier meaning. Patch 2 SHA-256:
`4d8ca0cfcbc0c85da152ec57400cff4fcc706c282bdb5164156d47477362edd3`.
The source copy is isolated inside the build directory; neither vendor
submodule nor installed firmware is changed.

The LE patch verifies each saved record by reading it back before publishing
the bond in RAM or reporting `bonded=true`. A failed or falsely successful
write invalidates the suspect RAM slot and detaches links that referenced it.
On table exhaustion it refuses the new bond instead of silently evicting an
existing peer. A failed sequence-number touch leaves the RAM sequence alone.
The patch also verifies deletion by reading the slot back. A failed deletion
reports an I/O error, quarantines the slot for this boot and emits no false
deleted event. A previous bond can reappear after reboot if flash deletion
failed; the owner must retry after independent backup. This is conservative:
the owner may need to delete an old LE bond to pair a new app once all four
LE bond slots are occupied.

Run `sh scripts/test-floss-le-bond-patch.sh` to replay both patches into a
disposable checkout. The test compiles the real SMP store functions against
injected flash, demonstrates that unmodified FLOSS fails the rejected-write
assertion, then verifies rejected and silent writes, reboot recovery,
successful replacement, rejection of false `bonded`/deleted events, failed
deletion and full-table preservation.
The patched focused test runs under AddressSanitizer and UBSan and the source
passes the eleven nonperformance FLOSS suites. An integrated, source-only
RP2040 build with both bond patches and power-on wake linked as version
`1798360008`, UF2 SHA-256
`bfad365fba2254b3d12d6085f012d4da4d7fa6ac102c9bb7a82f50e82b04143d`.
Physical LE pairing,
unexpected power loss during flash and Mac/iPhone interoperability remain
unverified. This extension is a prerequisite for a future authenticated BLE
configuration service, not that service itself.

## Optional SMP policy snapshot prerequisite

`0003-smp-config-snapshot.patch` adds a read-only copy of FLOSS's effective
global SMP configuration, including `set_config` normalization. It applies
after patches 1 and 2 when `GCU_FLOSS_SMP_CONFIG_GETTER=1`; the build script
rejects this flag without both durability patches. SHA-256:
`731c21b891c8249d08ac8c51e48fa39c7818771ec64fd27469b7b143d76a0e43`.
An explicit secure configuration mode could snapshot the prior policy, set
keyboard-only LE Secure Connections with MITM and a 16-byte key, then restore
that exact policy on exit. A getter alone does not serialize another mode's
policy changes; a mode ownership gate remains necessary.

`scripts/test-floss-smp-getter.sh` applies all three patches to a disposable
clone. Its simulator case verifies snapshot isolation, effective-value
normalization and restoration; two HCI/GATT simulator cases and all eleven
FLOSS nonperformance suites pass. A patched source-only RP2040 target build
passed at UF2 SHA-256
`f6841a653cbcb46453d172f0b3f82ab1a8130d409e3d9603fb41937a17e527a8`.
The service is not integrated or installed.

## Optional Classic delete durability extension

`0004-classic-delete-durability.patch` applies after patch 1 when
`GCU_FLOSS_CLASSIC_DELETE_DURABILITY=1` and `GCU_FLOSS_BOND_DURABILITY=1`.
It may be combined with patches 2 and 3. Its SHA-256 is
`d17f98ff13e7d3f6b49758a9a32bfda6ed4db7ca7505e30126f8c699b972751f`.
The source copy is isolated in the build directory. Reproduce the fault cases
and 11 FLOSS suites with `sh scripts/test-floss-classic-delete-patch.sh`.
The two integrated opt-in target builds and remaining physical limits are
recorded in [Classic delete qualification](../../docs/qualification/floss-classic-delete.md).

## Optional negotiated ATT MTU guard

`0005-att-negotiated-mtu.patch` corrects the server's inbound PDU limit to
use each connection's negotiated MTU. The isolated test and build procedure,
hash, failure reproduced on the pinned source and physical boundary are in
[ATT transport qualification](../../docs/qualification/floss-att-mtu.md).
It is selected only with `GCU_FLOSS_ATT_MTU_GUARD=1` plus the optional secure
BLE service and its bond/SMP prerequisites. The installed controller is
unchanged.
