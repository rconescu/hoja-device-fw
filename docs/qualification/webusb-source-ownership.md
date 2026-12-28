# WebUSB source ownership prerequisite

This source change does not alter the installed GCU firmware. It binds queued
configuration commands to the transport that owns the global WebUSB reply
sink. USB calls the existing `webusb_command_handler` entry point, which now
dispatches only while the USB sink is active. The legacy BLE and dongle task
queues call `webusb_command_handler_owned` with their own static sink pointer.
When another sink is current at dispatch, an out-of-date queue item or USB
packet is refused before it can change settings, update the live input view or
send a reply through that sink. The manufacturer wire format and command
handlers are unchanged.

`tests/gcu-qualification/test-webusb.sh` compiled the production WebUSB and
settings handlers under ASan/UBSan. It verified normal USB reads/writes,
malformed packet handling, a BLE-like owner accepting its own commands, and
USB and stale-owner read/write attempts being refused without mutating a
configuration block or sending a reply. The GCU 1 default-off build passed at
`SOURCE_DATE_EPOCH=1798412810`: UF2 SHA-256
`bb86f61dfde580e258202f35af0158bc392d00ac93e9b7dc228a8d900fa699ac`,
BIN SHA-256
`f2282364cb80dd1191e6abecc4311351275af16caf787f3c775e17544864218c`.
The experimental secure-service build with all three pinned FLOSS patches
also passed: UF2 SHA-256
`540aeefc3e34544f748aad9f16d2195d19adce0306061471a80dee4ec5b5fdae`,
BIN SHA-256
`f05d2bd763bf9b8235c800106799e5569bbc5429ef1ba411e4cb6ab865a14a54`.
Both builds are ignored local qualification artifacts, not installer images.

This check covers **command admission**, not exclusive ownership of the sink
for an entire asynchronous operation. `webusb_set_sink` is still unconditional;
an in-flight confirmation callback could run after another transport takes
over. Secure settings writes therefore remain disabled. Before enabling them,
add atomic or single-task sink claim/release, bind each asynchronous reply to
its originating session, cap the response queue, validate an explicit write
allowlist, and inject disconnect, competing-transport and power-loss failures.
The official HHL application has not been physically retested against this
source revision.
