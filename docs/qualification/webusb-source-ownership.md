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

## Guarded transport release

The BLE configuration disconnect and dongle stop paths now call
`webusb_set_sink_if_current` with their own static sink. A delayed disconnect
cannot reset a different transport's active sink or release its game-input
hold. The compiled production WebUSB fixture exercises a stale BLE-like
release after another sink has taken over, the successful current-owner
release, and a repeated stale release. ASan/UBSan passes. Default and
experimental secure-mode target builds pass at the pinned timestamp; their
UF2 SHA-256 values are respectively
`0b159712a180b8ab676e130ab2ad6b9617a861ad820f678e96d27d2249d3ea7a`
and `32fa40f092be1bf038bfd098bb3eeeef37083a0954a68cf7d56fc23e9877fc4f`.
These ignored artifacts are not installed or approved for deployment.

This guard covers stale release in the transport task, where sink changes
originate. It does not establish cross-core exclusive ownership, prevent a
previously saved sink from becoming obsolete while BLE owns the sink, or bind
deferred confirmations to a session. Secure writes remain disabled pending
those changes and fault-injection coverage. Physical HHL compatibility also
remains untested for this revision.
