# GCU-07 read-only authenticated RGB inspection

The debug Mac/iPhone secure-service probe reads the optional RGB header,
every declared rule and the low-battery RGB threshold through the existing
restricted WebUSB route. Each
response must match the current nonce and sequence, then receives an exact
ACK before the next request. The bounded reader rejects duplicate headers,
out-of-order rules, malformed records, extra records, duplicate thresholds
and thresholds outside the supported range. An empty set is valid only after
its threshold has been read. The probe reads the entire set twice and reports
success only when the count, ordered rules and threshold match. ATT
`insufficient resources` is retried within the existing bounded eight-second
result window; other errors fail the diagnostic. The probe changes no settings.
After two matching reads, it can export the existing checked `.gcrb` RGB
backup format, bound to the authenticated firmware pair. The owner chooses
the local file destination; no backup is written into Git. Raw rule records
are discarded when the check ends.

The source-only Swift tests cover zero, one and invalid rule sets, sequence
and retry boundaries. The full suite passed 66 Core tests (one owner-local
package-plan test skipped) and one Apple test; the native Mac and unsigned
iPhone builds compile.
The matching passes are a consistency check, not an atomic device snapshot:
a concurrent writer can still change and restore a record between reads.
This is not a physical CoreBluetooth interoperability test. Actual rules,
long-read timing, security prompts, link closure and coexistence with HHL
or Switch gameplay require a separately authorized opt-in firmware image and
physical qualification. The installed controller remains on its protected
baseline; this diagnostic is not available there.
