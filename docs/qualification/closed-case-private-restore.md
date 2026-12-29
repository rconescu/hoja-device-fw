# Closed-case private top restoration: experimental

The checked `PrivateClosedCaseRestore.command` launcher is a prepared route
for the currently installed `1798360006 / 0xB005` pair. Opening it without
arguments verifies the owner package and recovery kit and requests **no USB
operation or flash write**. The `--restore` mode has not yet been physically
qualified on the controller. Do not use it for routine configuration changes.
Any physical restoration needs separate owner authorization.

The same launcher also has an isolated `--trial` path to qualify one real
sector restore. Both `--trial` and `--restore` require a private flash-ID
receipt bound to the exact capture. The preserved 2026-12-28 capture received
that receipt through a supervised, non-writing check on 2026-12-29; see the
[physical session](closed-case-binding-20261229.md). An unbound capture still
stops before USB entry. This also prevents
an unbound backup from being restored onto another GCU-R4K with the same USB
port. The launcher now offers `--bind --snapshot
"/absolute/path/to/private-capture"`: it checks the running pair and nine
blocks, enters RP2040 BOOTSEL through the working application's USB command,
double-reads the private top, reads flash ID through a RAM-only picotool
helper, saves an owner-only receipt, and returns to normal USB. It performs
no controller flash write. The owner must be present in case normal return
needs an external Power-button cycle. This binding passed physically on
2026-12-29.

**Do not run `--trial` or `--restore` without separate explicit authorization
for their private-flash writes.**

The trial first requires two matching ROM reads identical to the verified
owner backup. It accepts only a pool layout where an older record has at
least two other historical copies and an unused `0xFF` tail byte. One typed
consent authorizes two exact images of that same 4 KiB sector: tail byte
`0xFF` to `0xFE`, then the original sector. It verifies the trial sector and
whole top area before restoring, and verifies both again afterward. A write
or readback failure leaves ROM available with the private backup; it does not
retry or reboot automatically. Successful restoration returns to normal USB
and compares versions and all nine settings blocks. The bounded `--trial`
passed physically on 2026-12-29; interruption and a nonbooting RP2040 remain
unverified.
After the private receipt is bound and separate owner write authorization is
given, its command shape is
`./PrivateClosedCaseRestore.command --trial --snapshot "/absolute/path/to/private-capture"`.

The route begins with the GCU booted in normal USB mode on the same Mac port
recorded by the private capture. It verifies the installed version, the
complete private backup and checksum, and all nine saved configuration blocks.
It sends the firmware's software BOOTSEL command; no SW14/SW15/SW16 access is
needed. The existing bounded restore backend then double-reads ROM flash,
asks the owner to confirm `GCU-R4K`, and asks `RESTORE GCU-R4K PRIVATE TOP`
only when sectors differ. It writes changed 4 KiB top sectors, checks each
readback and verifies the full 64 KiB. After a successful or entirely
prewrite operation, it software-reboots and checks normal firmware and all
nine settings blocks. After an interrupted sector write it leaves BOOTSEL
available for a separately reviewed retry.

For a future authorized qualification, the command shape is:

```sh
./PrivateClosedCaseRestore.command --restore --snapshot "/absolute/path/to/private-capture"
```

The exact private capture must be an owner-only direct child of
`GCU-R4K-Local` and contain `rp2040-top-64k.bin`, its `.sha256` sidecar,
`recovery-capture.json`, and the nine saved blocks. Keep the controller
closed while it boots. If it boots but the USB path fails, stop and diagnose
with the shell closed. The separately preserved hardware ROM procedure is
only a last resort if the controller cannot boot.

Source simulation covers a successful return, wrong Mac port, prewrite
failure and interrupted-sector handling. The underlying restore sequence
also has synthetic interrupted-write and readback tests. The physical trial
proves one exact older-sector restoration from a booting application. It does
not prove return after interrupted power, recovery from a nonbooting RP2040,
or restoration of real pairing data. The `hosts-v1` install gate stays closed.
