# Authenticated active-profile preflight (source only)

The firmware's existing read-only manufacturer profile INFO command reports
the active profile index. The opt-in authenticated BLE route now admits only
the exact three-byte `07 00 00` request. It rejects profile SWITCH, RENAME,
COPY, other indices, and trailing bytes. The manufacturer WebUSB handler and
normal HHL bearer are unchanged. The shared Swift codec makes the same
allowlist decision. A two-pass Core reader requires two identical valid
30-byte INFO replies before publishing an active index.

After the secure debug app reads all four saved profiles twice, it now reads
INFO twice through that same authenticated session and displays the matching
active index. A changed index or profile name stops the read. The owner can
export the private saved-profile backup only after the whole sequence passes.
This supplies a fresh active-profile prerequisite for a future guarded
inactive-profile restore; it does not enable a secure restore action. The
firmware's B7 handler independently rejects an active target and compares the
old record CRC at BEGIN and again in the settings task after COMMIT. An index
change after the INFO reads cannot turn a stale client decision into an
active-profile write.

Qualification: 100 Swift Core tests ran (one owner-local skip, zero failures), two Apple
tests passed, and Mac and unsigned iPhone release bundles built. The 16
secure-frame tests include nonce/sequence-bound INFO replies, two-pass
agreement and stale/malformed refusal. The compiled production secure GATT
callback passed ASan/UBSan, including two INFO exchanges and disallowed
forms. Two isolated opt-in RP2040 target builds at source epoch `1798435957`
matched at UF2 SHA-256
`d6a11d437ced1289cdd8b9effd36f796e9c29a208b54f9a7e238d330eba22842`.
Temporary build trees were automatically removed after hashing.

No firmware or app was installed. Actual Apple BLE pairing, transfer, INFO
reply timing, the active index under concurrent profile changes, HHL
coexistence and B7 physical flash behavior remain unverified. An explicit
owner action and separate deployment authorization are still required for
any future secure restore or firmware installation.
