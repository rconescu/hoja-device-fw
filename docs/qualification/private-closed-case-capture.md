# Closed-case private recovery capture for installed 1798360006 / B005

`PrivateClosedCaseCapture.command` is in the owner-local
`GCU-R4K-Enhancement-Installed-Hotfix-1798360005` package. It checks that
package, the installed-pair reference and the offline recovery kit. With no
arguments it prints a plan and does **not** open USB. Its `--capture` mode
requires a normally booting `GCU 1` on the Mac and a fresh output folder. It
switches the RP2040 into its existing HOJA USB update mode, reads the known
bootloader and complete 64 KiB private top area twice, returns to normal mode,
and compares the nine active configuration blocks and firmware versions. It
does not issue a flash erase or write. It does temporarily change the running
USB mode. Close HHL Gamepad Config before starting, keep the same USB port and
do not disconnect the cable until normal mode is reported.

In Terminal, from that package directory, first run:

```sh
./PrivateClosedCaseCapture.command
```

For a physical capture, choose a new folder directly inside `GCU-R4K-Local`:

```sh
./PrivateClosedCaseCapture.command --capture \
  --output "${PWD:h}/Private Recovery Capture 1798360006"
```

The backup contains private pairing and calibration data. Keep its directory
owner-only and outside all public repositories and cloud sync. Preserve the
`rp2040-top-64k.bin`, its `.sha256` sidecar, all `block-N.bin` files,
`manifest.json` and `recovery-capture.json` together. Do not rename files.
The output is published only after its readback and file-integrity checks
pass. An error after publication may mean normal-mode return was not verified;
keep the backup and check USB before any further operation.

This capture depends on functioning RP2040 application firmware and the HOJA
updater. It **does not** prove immutable RP2040 BOOTSEL entry, ESP32 ROM entry,
or that a damaged controller can restore this private area. The independent
ROM paths were observed historically, but full private top-area erase/write,
readback, reboot and restored pairing/calibration remain physically
unqualified. A future restoration requires separate owner authorization,
board-button access and the qualified ROM restore procedure. Keep the
`hosts-v1` installation gate closed until that trial succeeds.
