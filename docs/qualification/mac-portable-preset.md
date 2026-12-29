# Portable profile preset qualification

The `.hjpf` archive remains an owner-private, exact-device recovery backup.
The optional `.hjpp` file carries a narrow, public-hardware-bound preset for
another GCU-R4K running the **same RP2040 and ESP32 firmware pair**. It contains
no source device MAC, pairing record, stick calibration, profile name, input
mapping or opaque record bytes. An SHA-256 checksum detects accidental file
corruption; it is not authentication. Treat a file from an untrusted party as
untrusted configuration.

The Mac app requires a fresh nine-block private settings export and a
double-read four-profile export before preparing an inactive-slot import. It
checks the public fitted-input/RGB/haptic/motion inventory, exact firmware
pair, profile record schema and represented value ranges. It merges only
stick deadzone/snapback/curve tuning, motion preferences, haptic preferences
and six fitted RGB colors plus effect controls. The destination retains its
name, physical notch calibration, other RGB palette entries, input mappings,
reserved bytes and every other profile. The existing B7 transaction checks
the preflight archive again, writes one inactive record, and double-reads it
after a durable acknowledgement. A lost acknowledgement has an uncertain
outcome and is not retried automatically.

Automated checks: `PortableProfilePresetTests` covers cross-device merge,
source-private byte omission, preservation of nonselected destination bytes,
firmware/hardware mismatch and corrupted-file rejection. The independent
`test-portable-profile-layout.sh` pins the production C field offsets and
record length. A full-size, stateful B6/B7 USB transport test covers the
subsequent inactive-slot flash transaction and readback, including the
two-byte profile length that small fixtures previously did not exercise.
The signed app build covers the visible import and
export controls. No physical app save, restart persistence or actual
cross-controller transfer has passed. Installed firmware `1798534803` does
not expose the optional B6/B7 handlers.
