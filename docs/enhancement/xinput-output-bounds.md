# XInput output packet bounds

The XInput output callback accepted any packet of at least two bytes. A rumble
packet with header `00 08` then read bytes 3 and 4, and a player indicator
packet with header `01 03` read byte 2. Truncated transport packets could
therefore read past the supplied buffer. This behavior was present in the
source before the enhancement branch changed the XInput callback.

The callback now requires five bytes for rumble, three for player indicators,
and a non-null pointer. Its valid-packet event meanings are unchanged. The
callback lives in a separate source file so a host sanitizer test can compile
the production function without TinyUSB hardware dependencies.

`python3 -m unittest discover -s tests/gcu-qualification/xinput-output -p 'test_*.py'`
passes with AddressSanitizer and UndefinedBehaviorSanitizer. It allocates exact
short packet lengths, checks that they emit no events, and verifies valid
rumble, player and disconnect events. The combined GCU-R4K RP2040 target also
builds with all current enhancement flags enabled. Two isolated builds with
`SOURCE_DATE_EPOCH=1798120025` produced the identical UF2 SHA-256
`4b0266a7c924a33fa9811c56f555f54d907629c3bf3bb7528aaccce963268570`.
The ELF uses 454,124 bytes of flash and 133,792 bytes of RAM. The changed
target has not been installed; the working `1798120004 / 0xB005` pair is
untouched.
