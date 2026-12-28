# Closed-case RP2040 ROM top-area check

`PrivateClosedCaseROMTop.command` verifies a private capture from the installed
RP2040 `1798360006` / ESP32 `0xB005` pair. With no arguments it checks the
owner package and recovery kit and opens no USB interface. Its `--probe` mode
uses the **running application** to enter immutable RP2040 ROM BOOTSEL, reads
the full 64 KiB private top area twice through a pinned picotool, compares it
with the capture, reboots back to the application and verifies both versions
and nine settings blocks. It issues no flash erase or write.

Keep the controller closed and connected directly to the same Mac USB data
port used for the private capture. Close HHL Gamepad Config. From the
`GCU-R4K-Enhancement-Installed-Hotfix-1798360005` package, run:

```sh
./PrivateClosedCaseROMTop.command --probe \
  --snapshot "${PWD:h}/Private Recovery Capture 1798360006 20261228 FW01"
```

The private capture path must be an owner-only direct child of
`GCU-R4K-Local`; change the example folder name if your capture differs. The
tool validates the capture, current firmware, nine blocks and original USB
port before requesting BOOTSEL. It keeps temporary ROM reads inside that
owner-only folder and deletes them at exit. It reports only match or failure,
not pairing material. If USB does not return to normal after the tool ends,
unplug and reconnect to the same Mac port while holding A, then check the
installed versions before attempting another operation.

This checks a **software-entered ROM read path** while the application boots.
It does not prove application-independent recovery from a failed boot or
qualify a private-sector write. The controller must never be opened for this
probe. Full top-area restoration still requires separate authorization and
physical readback qualification.
