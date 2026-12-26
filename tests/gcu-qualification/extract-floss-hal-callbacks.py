#!/usr/bin/env python3
"""Compile the complete production HAL callback bodies in a host FLOSS test.

Extraction fails if a function is renamed or its opening/closing syntax changes.
The generated file is disposable and must never be edited as a test fixture.
"""

from pathlib import Path
import re
import sys


def extract(source: str, name: str) -> str:
    pattern = rf"(?m)^static void {re.escape(name)}\([^;]*?\)\n\{{"
    matches = list(re.finditer(pattern, source, re.S))
    if len(matches) != 1:
        raise SystemExit(f"expected one definition of {name}, found {len(matches)}")
    start = matches[0].start()
    close = re.search(r"(?m)^}\n", source[matches[0].end():])
    if close is None:
        raise SystemExit(f"no end of {name}")
    end = matches[0].end() + close.end()
    body = source[start:end]
    if re.search(r"(?m)^static (?:void|bool) ", body[len(matches[0].group()):]):
        raise SystemExit(f"nested definition while extracting {name}")
    return body


if len(sys.argv) != 2:
    raise SystemExit("usage: extract-floss-hal-callbacks.py path-to-HAL-source")
source = Path(sys.argv[1]).read_text()
required = {
    "_bt_hal_on_connected": (
        "floss_gap_bond_find(host)", "console_hosts_match_connected(", "settings_commit_blocks()"
    ),
    "_bt_hal_gap_event": ("FLOSS_GAP_EVT_PAIRING_COMPLETE", "ns_api_hook_set_usbpair("),
}
for function, tokens in required.items():
    body = extract(source, function)
    if any(token not in body for token in tokens):
        raise SystemExit(f"{function} contract moved; update the test seam")
    print(body)
