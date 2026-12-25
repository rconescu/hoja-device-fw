# Multi-console selection without changing the HHL pair record

The working `1798120004 / 0xB005` pair still uses HHL's single Switch host MAC and Classic link key. The optional ID 5 database is separate and cannot replace those bytes in the manufacturer settings block. HHL's `settings_commit_blocks()` schedules a later profile-store write, while `console_hosts_save()` writes ID 5 immediately. A scheme that changes both records as one selection is not atomic across power loss.

The connection planner therefore treats HHL's saved pair as authoritative for the legacy slot and does not write it when choosing a secondary console. In automatic mode it attempts that slot first, then distinct database hosts in priority order. A manual override returns exactly one database host; it does not silently fall back. If a manufacturer re-pair changes a key for the same MAC, the planner drops stale database metadata and its wake permission. If the HHL slot contains a MAC with a damaged key, no database key for that MAC is resurrected. An absent or invalid ID 5 record leaves the existing HHL connection path available. Console type and wake remain unknown until an explicit evidence source confirms them.

The pure planner is compiled from production `console_hosts.c` and passes ASan/UBSan cases for HHL/database key agreement, changed key, damaged key, missing database, deterministic priority, manual override and no inferred wake. It is not yet connected to FLOSS paging or the power-on wake hook. Thus the installed and current enhancement builds still connect to one HHL Switch pair. No secondary host has been physically paired or attempted.

## Live integration gate

1. Capture completed Classic pairing outside the USB/HCI callback. Do not block a pairing response on an ID 5 flash write. A failed ID 5 capture must leave the HHL pair usable.
2. Ensure the HHL `FORGET_HOST` operation cannot leave a usable secondary key for the same MAC after success. Test failure and power-loss ordering against both record stores and the FLOSS bond.
3. Page one host at a time with a bounded timeout, no duplicate MAC/key attempt and no fallback from an explicit manual override. Confirm the connected address before applying an associated profile.
4. Gate Switch 2 wake on matching native bond, matching Classic host/key and confirmed console type. A Switch 1 host cannot trigger the Switch 2 advertisement. Keep the current single-host wake path available while the multi-host feature is off.
5. Qualify HHL reads, writes, calibration, pairing and forget after enabling the feature; compare power-cycle and failed-update behavior. HHL will continue to show its legacy pair, while the new app exposes secondary slots. Do not claim that HHL can edit secondary slots.

The remaining live work is implementable offline, but it must be tested against the production callback and task boundaries before any experimental deployment. Physical multi-console and wake trials will still be required.
