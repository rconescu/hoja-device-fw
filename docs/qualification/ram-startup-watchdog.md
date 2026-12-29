# Closed-case watchdog-expiry diagnostic

The RP2040 application can enter immutable BOOTSEL using the existing USB
software command. A separate no-flash UF2 in
`recovery/ram-startup-watchdog/` runs only from RP2040 SRAM. It requests the
installed HOJA updater in the watchdog scratch registers, arms a 1.5-second
watchdog, and intentionally lets that watchdog expire. This tests whether the
*installed* loader can take that request after a natural watchdog reset. The
ordinary software reboot test does not establish this behavior.

The exact reviewed UF2 has SHA-256
`ee11aeafeeb3e9e0a85b9403e286277a7a633d0d0164fc084042a55af71a1444`,
11,776 bytes, and payload addresses `0x20000000` through `0x200016ff`. It
has no flash payload. The launcher `scripts/gcu-ram-watchdog-probe.py` is
plan-only by default. Its live `--probe` route checks the exact installed
`1798360006 / 0xB005` pair, all nine settings blocks and owner-only private
backup, records the installed loader and top-flash hashes via ROM reads, loads
the SRAM UF2, checks for same-port HOJA updater enumeration, reads both
protected regions again, and reboots to the original application. It has no
erase, program or persistent configuration command. It rejects a moved USB
port or unexpected device. If ROM remains available on an error, it requests
a same-port ROM reboot; if the updater remains available, it requests a
same-port updater reboot. A failed return still needs operator observation.
The live route requires a terminal and a typed confirmation so it cannot
start unattended.
The exact UF2 is preserved locally at
`GCU-R4K-Local/GCU-R4K-RAM-Watchdog-Probe/gcu-r4k-ram-startup-watchdog.uf2`;
the source and checked hash remain in the personal firmware fork.

Offline qualification:

- RP2040 no-flash target build passed with Pico SDK 2.2.0. The UF2 span and
  SHA-256 above were checked by the recovery kit's UF2 parser. A separate
  clean build produced the same UF2 hash.
- The production SRAM helper's scratch and watchdog calls passed the
  ASan/UBSan host test in `tests/gcu-qualification/startup-guard/run.sh`.
- Three simulated launcher transitions passed in
  `tests/gcu-qualification/ram-startup-watchdog.py`: successful updater and
  normal return, changed private flash with ROM return, and changed settings
  before ROM entry.
- The plan-only launcher verified the actual owner-local package and current
  private capture, without opening USB.

**Physical status:** the supervised, non-writing test passed on the installed
`1798360006 / 0xB005` pair on 2026-12-28. The loader entered `GCU 1 Update`
after the SRAM helper's natural watchdog expiry. Protected regions matched
before and after; normal firmware and all nine settings blocks returned.
See the [physical receipt](closed-case-physical-20261228.md). This proves the
installed loader's tested watchdog path, not the uninstalled startup guard's
handling of an arbitrary application fault. An application that cannot boot
or communicate cannot accept software BOOTSEL entry. Keep the shell closed
for every booting or USB-operable state, including a failed probe. Hidden
switches are reserved for a controller that will not boot.

This diagnostic does not authorize a firmware install. The default-off
startup guard and private flash restore remain separate, uninstalled
qualification items. A watchdog check cannot guarantee that every possible
future application failure will recover without hardware access.
