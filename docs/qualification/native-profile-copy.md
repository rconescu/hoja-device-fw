# Native inactive-profile copy: offline qualification

The Mac and iPhone apps now offer the manufacturer's existing profile COPY
command (`[7, 3, destination, source]`) for two different **inactive** saved
profiles. The destination keeps its own name; its saved settings become the
source's saved settings. The active profile and live settings are untouched.
The app refuses an active source because HHL copies *live* settings from that
slot, which may differ from its saved record. It refuses an active destination
because HHL applies the source settings live in that case. Those workflows
need separate qualification.

The workflow requires exported, device-and-firmware-bound `.hjb2` and `.hjpf`
private backups. All four saved names must match the current manufacturer
INFO list. Immediately before the write it reads source and destination raw
records twice over the opt-in `0xB6` snapshot command and requires exact
matches with the exported archive. It accepts only the successful, exact HHL
COPY acknowledgement with the same active slot and destination name. It then
reads the entire destination record twice and requires its original name plus
the source's settings bytes. No stale packet is queued for retry. A timeout,
link loss, busy reply or mismatch leaves the result unverified and invalidates
the in-app backups. The owner must read and export fresh backups before any
retry. The app rejects other configuration requests while the copy is active.

Offline evidence:

- Two Core tests exercise successful read/ACK/readback, active-slot refusal,
  stale archives, changed records, rejected and wrong-host acknowledgements,
  and incomplete destination verification.
- Seven production virtual-profile tests pass, including a copy that survives
  a process restart with the active slot and other three records unchanged,
  plus interrupted writes that retain the old whole record.
- The full Swift suite passes: 95 Core tests (one optional owner-local skip),
  two Apple tests. Mac and unsigned arm64 iPhone release bundles build.

The installed `1798360006 / 0xB005` pair lacks the optional saved-profile
snapshot command, so this editor is unavailable there. The owner has not
authorized an enhancement installation. Live CoreBluetooth transaction,
power-cycle persistence, HHL coexistence and physical flash fault behavior
remain unverified. The `.hjpf` archive is a configuration backup, not the
independent firmware recovery kit.
