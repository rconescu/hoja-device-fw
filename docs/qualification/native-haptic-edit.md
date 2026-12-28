# Native haptic settings editor

The existing Mac and iPhone configuration view now offers an editor for the
manufacturer's eight-byte haptic block. It requires a freshly exported,
device- and firmware-bound active-settings backup. The shared decoder accepts
only HHL block version `0x11` and a canonical trigger-rumble flag (`0` or
`1`). It exposes the stored motor strength (`0–255`) and trigger-rumble
setting. A change produces a new bound backup with only the selected bytes
changed; the five reserved bytes, calibration, mappings and other blocks keep
their exact values.

The confirmation uses the existing guarded active-settings restore: two
matching prewrite reads, one changed block staged and checked, `SAVE_ALL`
acknowledgement, then two complete matching reads of all nine blocks. An
interrupted or failed save requires a fresh backup before another edit. The
app tells the owner to restart the controller after a motor-strength change;
the production haptics driver initializes that setting at startup. The
official HHL editor remains supported for ordinary configuration.

Two focused codec/transaction tests pass, including unknown-version and
invalid-trigger rejection, unchanged-byte preservation and the guarded save
sequence. The complete Swift run passed 102 Core tests (one optional
owner-local kit test skipped) and two Apple tests. Both the ad hoc signed Mac
release bundle and unsigned arm64 iPhone bundle built. Neither app
was installed or connected to a controller for this editor. Live BLE/HHL
coexistence, durable write/readback and motor behavior need physical testing.
No controller firmware or configuration was modified.
