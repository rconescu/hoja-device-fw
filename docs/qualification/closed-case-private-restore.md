# Closed-case private top restoration: experimental

The checked `PrivateClosedCaseRestore.command` launcher is a prepared route
for the currently installed `1798360006 / 0xB005` pair. Opening it without
arguments verifies the owner package and recovery kit and requests **no USB
operation or flash write**. The `--restore` mode has not yet been physically
qualified on the controller. Do not use it for routine configuration changes.
Any physical restoration needs separate owner authorization.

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
also has synthetic interrupted-write and readback tests. These results do
not prove a physical private flash write, return after power loss, or
restoration of real pairing data. The `hosts-v1` install gate stays closed.
