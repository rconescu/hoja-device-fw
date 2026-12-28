# Native Switch face-button mapping editor

The native Mac and iPhone views now offer a restricted editor for the four
physical GCU A/X/B/Y face buttons in HHL's existing Switch input profile.
This is application source only; the installed `1798360006 / 0xB005` firmware
and its settings were not changed. The official HHL configuration app retains
the full remapper, including other inputs and output modes.

The shared codec pins `inputConfig_s` v`0x14`, the 36 five-byte Switch slots,
the physical input enum order and Switch A/B/X/Y output codes. A production C
layout check guards those assumptions; `rp2040/gcu_1/main.c` supplies the
GCU A/X/B/Y to South/East/West/North mapping. An existing face output outside those
four codes is rejected and left for HHL's full editor. A changed output edits
only that slot's `output_code` byte. Input mode, threshold, static output,
other profiles, pairing and calibration remain byte-for-byte intact.

Both views require a current exported private nine-block backup, explicit
confirmation and the existing guarded HHL restore path. That path double-reads
current settings before writing, checks the staged input block, requires the
manufacturer Save All acknowledgement and double-reads all nine blocks after
save. A failed or uncertain restore requires a fresh inspection before retry.

The layout guard and two focused Swift tests pass, including exact byte
preservation, guarded restore and invalid-layout rejection. The full Swift
suite passed 108 Core tests (one optional owner-kit skip) and two Apple tests.
The Mac release bundle and unsigned arm64 iPhoneOS bundle build. The firmware
protocol and block layout were unchanged, so the prior official HHL virtual
app checks were not repeated for this app-only increment.

Physical acceptance still requires a fresh private backup, one deliberately
changed mapping, confirmation with the official HHL app, power-cycle
persistence, normal input behavior, A + Power startup and Switch 2 HOME wake.
The apps were not installed or connected to the controller in this increment.
