# Native app Bluetooth disconnect fence

The Mac/iPhone configuration client previously cleared its active peripheral
immediately after requesting cancellation. A new scan and connection could
start before Core Bluetooth reported the old link's terminal callback. That
left a possible overlap between old queued GATT activity and a new session.

The client now enters `disconnecting` after cancellation, closes its existing
configuration session and refuses scans and connects until the matching
`didDisconnectPeripheral` or `didFailToConnect` callback. A callback for another
peripheral cannot release the fence. A 20-second overdue cancellation shows a
restart instruction and retains the fence rather than guessing the old link is
gone. The app also disables the Disconnect button during this state. The
existing read/write session guards remain in place.

Apple documents `cancelPeripheralConnection` as asynchronous and states that
pending commands may or may not complete. Its `didDisconnectPeripheral`
documentation says the peripheral delegate receives no more callbacks after
that point, and its `connect` documentation allows cancellation of a pending
connect. These callbacks are the relevant release boundaries:

- https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/cancelperipheralconnection(_:)
- https://developer.apple.com/documentation/corebluetooth/cbcentralmanagerdelegate/centralmanager(_:diddisconnectperipheral:error:)
- https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/connect(_:options:)

Qualification: `swift test -c release` passed 126 Core tests (one optional
owner-local skip) and two Apple tests. Both Mac and unsigned arm64 iPhone app
bundles built. These tests cover the existing configuration transactions, but
do not emulate Core Bluetooth callback ordering. Live disconnect/reconnect,
radio-off during cancellation, and a deliberately stalled cancellation still
need app/device testing. No controller firmware, configuration or pairing
state was changed.
