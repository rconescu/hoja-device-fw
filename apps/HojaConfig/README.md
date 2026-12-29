# GC Ultimate macOS configuration application

Build the Apple Silicon macOS 14+ application with `./build-mac-app.sh`. The
script verifies the pinned `vendor/libusb-1.0.30.tar.bz2` SHA-256 digest,
builds libusb into the ignored `.build/` directory, bundles its LGPL license,
and signs the local application. The output is
`.build/HojaConfigMac.app`. `swift test` runs the shared protocol, transaction,
USB safety, and offscreen view tests. For local tests against the bundled
dependency, set `PKG_CONFIG_PATH` to
`.build/libusb-macos14/install/lib/pkgconfig`.

The **USB device** page is currently a separate read-only manufacturer USB
path. It identifies one connected `GCU 1`, reads firmware and hardware flags,
compares two complete passes of all nine configuration blocks before allowing
a private backup export, and can show a bounded live diagnostic input stream.
The native C bridge rejects settings, bootloader, and firmware-write commands.
Do not commit the exported backup: it contains device-specific configuration,
calibration and pairing data. The USB transport and double-read workflow passed both a stateful
simulated controller and a non-writing test against the attached GCU at
`1798534803 / 0xB005`. Live USB input decoding passed too. GUI interaction,
private file export and settings persistence have not been physically qualified
in this application.

The main configuration pages use the optional BLE configuration service. The
protected installed diagnostic firmware pair has not been shown to expose
that service, so those editors are not yet a replacement for HHL Gamepad
Config on the installed controller. Many editor transactions are source-level
and simulated-device qualified; live read/edit/save/restart testing remains.
The **Firmware** page verifies a standalone package and opens its independent
installer/recovery launchers. This application never bypasses their checks or
promises recovery from an application that cannot boot.

See [the capability matrix](../../docs/qualification/mac-app-capability-matrix.md)
for every supported and outstanding feature. The iPhone target exists as
preserved source and is outside the current release scope.
