# RP2040 USB report freshness under modeled faults

`tests/gcu-qualification/test-usb-report-gate.py` extracts the complete
production `_usb_hal_on_sof` and `transport_usb_task` callback bodies from
the protected `1798120004` library source (`1993ebf`) and the current library.
It compiles each with the same deterministic USB, scheduler, input and
configuration-stream shims under ASan/UBSan. The callback bodies have the same
SHA-256, `0ae0dc10de3b104d3018537fa45014ed8467d06d2c1b64f214f889038af4515f`;
there is no source change or claimed USB speed gain.

The test withholds USB mount, report readiness and required task completion,
rejects one HID send after a ready check, then changes physical input before
the next SOF. The next delivered report contains the new input, and the
rejected send is never marked delivered. A concurrent raw WebUSB input stream
does not suppress the game report; a separate configuration sink suppresses
only that extra raw stream. Over 6,000 modeled 1 ms SOFs, the existing 8/8/9
schedule generated and delivered 720 reports. A separate 8,192-tick fault
fixture varied readiness, required work, report-generation success, send
success and input. It delivered 5,593 fresh reports, with 932 failed HID send
attempts and 407 calls that generated no report. Its **modeled** delivered
report gap distribution in ms was min/median/p95/p99/max `1/1/3/4/5`,
identical for baseline and current.

This is execution of production callback bodies with mocked USB and scheduler
boundaries. It does not execute the complete RP2040 firmware, TinyUSB, a
physical USB host, real ADC/button sampling or the Switch 2. The injected
fault rates are deterministic test values, not measured device failure rates.
Actual input-to-console latency, USB transaction timing, jitter, and missed
reports remain physical qualification items. No controller or firmware was
modified.
