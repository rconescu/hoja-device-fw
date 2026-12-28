# Native saved-profile rename: offline qualification

The Mac and iPhone configuration apps now offer the manufacturer's existing
profile RENAME command for a selected saved profile. This is an app-only increment;
the installed `1798360006 / 0xB005` firmware pair is unchanged. The official
HHL application remains the established configuration route.

The app requires both a current exported `.hjb2` active-settings backup and
the optional exported `.hjpf` snapshot of all four durable profile records.
Those archives must match the same device MAC and firmware pair. Since the
installed firmware lacks the optional saved-profile snapshot command, this
native write path is unavailable on the installed pair. It is intended for a
future separately authorized, opt-in firmware candidate.

The app also compares all four visible INFO names with the corresponding raw
saved-record names in the exported `.hjpf` archive before starting the write.
An older archive with a renamed profile is rejected even if its device MAC and
firmware pair still match. Matching names alone cannot prove every saved
setting byte is current; an external configuration change without a rename
still requires a fresh backup.

The owner can rename any one of the four saved profiles without switching
the active slot. The name must be nonempty,
printable UTF-8, at most 23 encoded bytes, and unchanged leading/trailing
whitespace is refused. The transaction checks a complete ordered profile INFO
list twice before sending `[7, 2, selected, 0, name]`. It accepts only a matching
successful 30-byte manufacturer acknowledgement, then reads the complete list
twice again and checks the selected name, all other names and the unchanged active
slot. A timeout, disconnect, busy reply or mismatch leaves the result
unverified; the app never retries a possibly completed write automatically.
The saved backups are invalidated in app state when the write is dispatched.

Offline evidence:

- Three new Core tests exercise active and inactive rename, stable preflight,
  exact request/ACK, two readbacks, malformed names, stale lists and disagreement.
- The production WebUSB/profile task virtual-flash fixture sends the active
  RENAME, waits for the deferred save acknowledgement, restarts the virtual
  controller, and confirms only the selected record's 24-byte name changed.
- The full Swift suite passes: 93 Core tests (one owner-local skip) and two
  Apple tests. Both Mac and unsigned iPhone release app bundles build.
- The additional stale-backup test rejects a changed name in any of the four
  records and rejects an incomplete INFO list.

Physical CoreBluetooth exchange, file-export UX, power-cycle persistence and
official HHL round trip remain unverified. This does not qualify profile COPY,
inactive-profile settings editing or the authenticated BLE service. A profile rename
cannot be treated as verified if its link drops after dispatch.
