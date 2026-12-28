# Guarded saved-profile restore in the experimental native app

The debug-only Mac/iPhone secure view can now import a private `.hjpf` archive
and offer restoration of one changed **inactive** HHL saved profile. It requires
a current `.hjpf` export from the same controller and firmware pair. The app
compares the imported archive with that exact exported snapshot and requires
an explicit choice and confirmation. No pairing data, firmware, active
settings block, or other profile is intentionally written.

After confirmation, the app reconnects to the experimental authenticated BLE
service. It reads the firmware identity, all nine manufacturer settings
blocks twice, all four saved profiles twice and the active-profile INFO reply
twice. The existing `HojaProfileRestoreTransaction` refuses a changed current
archive, device identity, firmware pair, active target, unchanged target, or
record-size mismatch. The app checks for a negotiated 56-byte write before
BEGIN, then sends the existing B7 BEGIN/CHUNK/COMMIT sequence one request at
a time. Each result must match the nonce and command sequence and be ACKed.
After the durable COMMIT reply, it reads the target record twice through B6.
It never retries a lost COMMIT or uncertain save; a disconnect or timeout
requires a fresh full profile read before another attempt. A successful
restore invalidates the prewrite backup shown in the view.

The transaction and authenticated frame integration passed the Core tests in
[the read qualification](secure-profile-read.md); the compiled production
GATT callback and virtual-flash B7 handler passed their earlier source tests
in [route qualification](secure-profile-route.md). For this app integration,
the full Swift suite passed 100 Core tests (one owner-local skip, no failures)
and two Apple tests; both the Mac and unsigned iPhone release app bundles
built. The app delegate and file importer were compiled, but live BLE and
interactive restore UX were not exercised against a physical controller.

The protected installed `1798360006 / 0xB005` pair does not expose the secure
service or B7. No firmware, app or profile was installed or modified. The
experimental service needs its separate firmware deployment and physical
qualification before this restore can be used. The ordinary HHL-compatible
profile editor and independent recovery kit remain available.
