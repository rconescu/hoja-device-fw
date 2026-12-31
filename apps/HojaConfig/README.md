# Leviathan macOS configuration application

Build the Apple Silicon macOS 14+ application with `./build-mac-app.sh`. The
script verifies the pinned `vendor/libusb-1.0.30.tar.bz2` SHA-256 digest,
builds libusb outside the repository, bundles its LGPL license,
and signs the local application. The output is
`~/Library/Caches/LeviathanBuild/Leviathan.app` by default; set
`LEVIATHAN_BUILD_ROOT` to use another external directory. Each build removes
the prior Swift scratch output, app bundle, libusb build and Mac build logs
from that directory before compiling. A failed build removes its partial
outputs. Before the next Mac application build, inventory and clear superseded
app archives elsewhere, then replace the installed app after the new build is
verified; retain only the latest app build. Owner-private recovery and firmware
qualification packages are separate from application build scratch data. The
visible app name
and icon come from the approved
[Leviathan v2 brand kit](../../docs/brand/leviathan.md); the bundle identifier,
internal executable name and preferences domain are retained so an upgrade
uses the same application identity. `swift test` runs the shared protocol, transaction,
USB safety, and offscreen view tests. For local tests against the bundled
dependency, set `PKG_CONFIG_PATH` to
`~/Library/Caches/LeviathanBuild/libusb-macos14/install/lib/pkgconfig`.

The build defaults to an ad-hoc local signature. For an installed development
copy, set `LEVIATHAN_CODESIGN_IDENTITY` to the SHA-1 hash of an available Apple
Development signing identity before running `./build-mac-app.sh`. The bundled
libusb and app are signed with the same identity. Verify the resulting bundle
with `codesign --verify --deep --strict ~/Library/Caches/LeviathanBuild/Leviathan.app`. Apple Development
signing is for local testing; distribution still requires its own signing and
notarization qualification.

`python3 ../../scripts/leviathan-app-upgrade.py` is a read-only application
upgrade plan. With `--install`, it requires the typed phrase `INSTALL LEVIATHAN`,
checks the signed bundle and existing bundle identifier, replaces one older
named app in the chosen Applications directory, and removes the old bundle
only after the replacement verifies. It does not run during a build and is not authorized to install
on the owner's Mac as part of this source migration. The bundle identifier
keeps existing macOS permissions and preferences in the same domain; no user
configuration migration is needed. If an old copy lives in `/Applications`,
select that directory explicitly with `--destination /Applications` rather
than installing a second copy in `~/Applications`.

The **USB device** page is a separate native manufacturer USB path. It
identifies one connected controller whose compatibility USB name is `GCU 1`,
reads firmware and public hardware flags,
compares two complete passes of all nine configuration blocks before allowing
a private backup export, and can show a bounded live diagnostic input stream.
An additional hardware inventory lists supported input channels, LED groups,
battery/PMIC/fuel-gauge parts and motion, vibration and radio capabilities.
The normal C read entry point rejects every mutation. A separate guarded
settings entry point accepts only bounded manufacturer block chunks and
SAVE_ALL. The GUI requires a fresh matching private backup export, verifies
the selected prior backup belongs to this same controller and firmware pair,
rechecks the current state, stages changed blocks, saves once, and verifies
the final state twice. The USB page also exposes guarded editors for fitted
triggers, stick dead zones, response curves, snapback, vibration, base RGB
behavior and default modes through the same transaction. It also offers
selected Switch face/D-pad/shoulder/menu mapping, hardware-gated analog
trigger activation and motion sensitivity. A further per-mode editor supports
one digital-to-digital/D-pad mapping at a time across the hardware-supported
Switch, XInput, SNES, N64, GameCube, Steam and Wii profiles. Its mode list is
filtered by the controller's capability flags; analog, stick and special
gesture mappings remain in HHL's editor. Stick-axis inversion appears only
where the manufacturer reports support. It stops on uncertain outcomes
without retrying.
Stationary IMU calibration uses a third, exact-command USB gate. It requires
the detected gyro, a freshly exported private backup and explicit owner
confirmation. The existing calibration state machine checks the changed
offset bytes, saves once, then verifies every settings block twice. This
workflow has only been exercised on a stateful simulated device; it has not
calibrated the connected controller.
The USB page can request the manufacturer's one-second motor pulse when the
public hardware inventory reports a fitted vibration motor. That exact
command has its own nonpersistent gate and acknowledgement check. It has not
been physically actuated from this app.
Both-stick and both-trigger calibration now have guided USB Start and Finish
actions. The app keeps the same USB connection throughout sampling, checks
the manufacturer-calculated values, preserves stick response curves, saves
once and verifies all nine settings blocks twice. Start requires public input
capabilities and a freshly exported private backup. Abandoning or losing USB
requires an ordinary power cycle and a fresh read before retrying. The
installed GCU passed a read-only layout check; the actual calibration workflow
has not been run on it.
The C bridge has no bootloader or firmware-write API.
Do not commit the exported backup: it contains device-specific configuration,
calibration and pairing data. The USB transport and double-read workflow passed
both a stateful
simulated controller and a non-writing test against the attached GCU at
`1798534803 / 0xB005`. Live USB input decoding and public hardware inventory
passed too (29 inputs, six LED groups). GUI interaction,
private file export, guarded settings edits and persistence have not been
physically qualified in this application.

The main configuration pages use the optional BLE configuration service. The
protected installed diagnostic firmware pair has not been shown to expose
that service, so those pages do not yet provide every HHL operation on the
installed controller. The USB page covers the listed basic settings; many
other editor transactions are source-level
and simulated-device qualified; live read/edit/save/restart testing remains.
The USB page also reads four manufacturer profile names and the active slot
twice through the production INFO command. This read cannot switch profiles.
The **Firmware** page reads the installed pair over USB, requires export of a
fresh device-bound private settings backup, verifies the selected package and
opens its independent installer/recovery launchers. It records the requested
pair for a later USB version check. Terminal remains responsible for actual
installation, separate processor confirmations, progress and recovery; opening
it does not mean an update succeeded. This application never bypasses those
checks or promises recovery from an application that cannot boot.

See [the capability matrix](../../docs/qualification/mac-app-capability-matrix.md)
for every supported and outstanding feature. The iPhone target exists as
preserved source and is outside the current release scope.
