#!/usr/bin/env python3
"""Extract the exact production haptic command and task bodies for a host test."""

from pathlib import Path
import re
import sys

if len(sys.argv) != 2:
    raise SystemExit("usage: extract-haptic-commands.py path-to-haptics.c")
source = Path(sys.argv[1]).read_text()
required = {
    "haptic_config_cmd_session": "_test_reply_session = session",
    "haptic_config_cmd": "haptic_config_cmd_session(cmd, cb, webusb_session_capture())",
    "haptics_task": "webusb_command_confirm_cb_session(_test_reply_session",
}
for name, marker in required.items():
    pattern = rf"(?m)^void {name}\([^;]*?\)\s*\{{"
    matches = list(re.finditer(pattern, source, re.S))
    if len(matches) != 1:
        raise SystemExit(f"expected one production definition of {name}")
    start = matches[0].start()
    body = source[start:]
    depth = 0
    end = None
    for index, char in enumerate(body):
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                end = index + 1
                break
    if end is None or marker not in body[:end]:
        raise SystemExit(f"{name} test seam changed")
    print(body[:end])
