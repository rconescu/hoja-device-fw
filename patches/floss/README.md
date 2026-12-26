# Pinned FLOSS Classic bond durability patch

The installed controller and the source dependency in `library/HOJA-LIB-RP2040/external/floss` are unchanged. The patch targets FLOSS commit `02cd2e3a9a93a3ae9c731c7627510ad70e322efb` and is **not** linked into a GCU firmware image. It stays separate until a maintained personal FLOSS fork or upstream change can be pinned and the full RP2040 release qualified.

`0001-classic-bond-durability.patch` changes Classic bond persistence to verify the stored versioned record, reconcile its RAM slot after a failed write, return an error from `floss_gap_bond_add()`, and avoid claiming a durable bond when a live pairing's store write fails. Its deterministic test HAL injects a rejected write and a completed write followed by an I/O error. The failing test was first run against the unmodified dependency: `floss_gap_bond_add()` returned `FLOSS_OK` when the HAL returned `FLOSS_ERR_IO`. With the patch, the focused failure and replacement tests and all eleven nonperformance FLOSS suites pass.

Reproduce from a clean local checkout with `sh scripts/test-floss-bond-patch.sh`. The script checks the pinned source revision, applies the patch only to a disposable local clone and runs the FLOSS test suites. The patch SHA-256 is `b7815d017226f3e0793ecc2b2fd81658b8a3f28685391bd816b323cba9168962`.

This patch handles Classic save and touch, not the LE SMP bond cache or unsuccessful Classic deletion. It does not prove behavior during physical flash power loss, and it does not make the installed `0xB005` radio image or `1798120004` RP2040 firmware different. An integrated candidate will require a pinned dependency revision, full target build, profile/configuration regression and physical validation.
