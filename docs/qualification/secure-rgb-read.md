# GCU-07 read-only authenticated RGB inspection

The debug Mac/iPhone secure-service probe now reads the optional RGB header
and every declared rule through the existing restricted WebUSB route. Each
response must match the current nonce and sequence, then receives an exact
ACK before the next request. The bounded reader rejects duplicate headers,
out-of-order rules, malformed records and extra records. An empty set is
valid. ATT `insufficient resources` is retried within the existing bounded
eight-second result window; other errors fail the diagnostic. The probe
changes no settings and discards the rule records when the check ends.

The source-only Swift tests cover zero, one and invalid rule sets, sequence
and retry boundaries. The full suite passed 66 Core tests (one owner-local
package-plan test skipped) and one Apple test; the native Mac and unsigned
iPhone builds compile.
This is not a physical CoreBluetooth interoperability test. Actual rules,
long-read timing, security prompts, link closure and coexistence with HHL
or Switch gameplay require a separately authorized opt-in firmware image and
physical qualification. The installed controller remains on its protected
baseline; this diagnostic is not available there.
