# HCI command response watchdog qualification

The RP2040 ESP32 transport tracks the oldest outstanding HCI command and declares a radio fault after three seconds without an answer. Previously, any Command Complete (`0x0e`) or Command Status (`0x0f`) event cleared that pending flag, regardless of its opcode or packet length. A late response to another command could therefore mask a hung command and delay recovery. This is a source-level reliability defect; there is no evidence it caused a physical failure in the installed `1798120004 / 0xB005` pair.

The transport now parses the event header and opcode before disarming the timeout. Complete and Status have distinct opcode offsets. An unrelated or malformed event leaves the pending command intact. The change applies to both host-stack choices through the shared `_handle_packet` path. It does not change HCI serialization, the ESP32 image, pairing records or the protected installed firmware.

Reproduce the focused check from the repository root:

```sh
cc -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined \
  -fno-omit-frame-pointer -I library/HOJA-LIB-RP2040/include \
  tests/gcu-qualification/hci-command-answer-test.c \
  -o /tmp/gcu-hci-command-answer-test
/tmp/gcu-hci-command-answer-test
```

The test covers matching Complete and Status events, another opcode, insufficient declared parameters, truncated transport data, a noncommand event and a null pointer. It passed with ASan and UBSan. Both the default and the combined power-on wake, multi-host, RGB, profile and automation RP2040 target builds completed using the production transport source. Their ignored logs are `.git/qualification/hci-command-target.log` and `.git/qualification/hci-command-combined.log`; combined UF2 SHA-256 is `05594b1ca8724ed5827e00040a350796c2ab8d792ad80daa1d04866431b54777`. A second clean combined build in `.git/qualification/hci-command-combined-repeat` produced a byte-identical UF2. The first combined configure attempted mutually exclusive powered-HOME and power-on wake flags, was rejected by the existing CMake gate before compilation, and was rerun with power-on wake only. Generated images and logs remain under ignored `.git/qualification/`; neither image is an approved deployment candidate. Physical fault behavior, transport scheduling and gameplay regression remain unverified.
