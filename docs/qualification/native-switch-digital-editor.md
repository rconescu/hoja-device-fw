# Native Switch digital-button mapping editor

The shared Mac/iPhone configuration view now edits one physical GCU D-pad,
L/R shoulder, Start or Select output at a time in the existing HHL Switch
input block. It does not edit HOME, trigger, paddle or stick-direction input
slots. The official HHL application remains the full remapper.

The codec requires `inputConfig_s` version `0x14` and a supported existing
Switch output. A production C layout check pins the input enum positions,
five-byte slot size, output-code offset and supported Switch output values.
Only the selected slot's one output byte changes; the remainder of the input
block and the other eight manufacturer blocks are copied verbatim. The app
requires a current exported private backup, explicit confirmation and the
existing guarded HHL save transaction: two matching preflight reads, staged
block check, save acknowledgement and two complete final readbacks.

The focused Swift tests cover every listed physical slot, rejection of an
unknown layout/output, exact-byte preservation and the guarded restore state
machine. The layout check, full Swift suite, Mac release app build and unsigned
arm64 iPhoneOS bundle build passed. This is application source work only: no
controller firmware or settings were written. The firmware configuration
protocol was unchanged, so the earlier official HHL virtual-controller check
was not repeated for this editor.

Physical acceptance requires a fresh private backup, a deliberate mapping
change in the native app, comparison with the official HHL app, persistence
after a controller power cycle, normal Switch input, A + Power startup and
Switch 2 HOME wake. The native apps have not completed this live round trip.
