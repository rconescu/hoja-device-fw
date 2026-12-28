#!/usr/bin/env python3
"""Run the exact RP2040 USB report callbacks with deterministic host shims."""

from pathlib import Path
import hashlib
import re
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
LIBRARY = ROOT / "library/HOJA-LIB-RP2040"
SOURCE = "src/hal/rp2040/usb_hal.c"
BASELINE = "1993ebf"  # Protected installed 1798120004 library source.
CONTRACTS = {
    "_usb_hal_on_sof": ("tasks_mark_frame_isr()", "_usb_sendit = true"),
    "transport_usb_task": ("core_get_generated_report(", "hhl_tusb_report_send(",
                           "tasks_mark_sent()"),
}


def extract(source: str, name: str) -> str:
    pattern = rf"(?m)^(?:static )?void {re.escape(name)}\([^;]*?\)\n\{{"
    matches = list(re.finditer(pattern, source, re.S))
    if len(matches) != 1:
        raise RuntimeError(f"expected one definition of {name}, found {len(matches)}")
    end = re.search(r"(?m)^}\n", source[matches[0].end():])
    if end is None:
        raise RuntimeError(f"missing closing brace for {name}")
    body = source[matches[0].start():matches[0].end() + end.end()]
    if any(token not in body for token in CONTRACTS[name]):
        raise RuntimeError(f"{name} moved outside the test seam")
    return body


def run(label: str, source: str) -> str:
    bodies = "\n".join(extract(source, name) for name in CONTRACTS)
    with tempfile.TemporaryDirectory(prefix="gcu-usb-report-") as directory:
        temp = Path(directory)
        (temp / "generated-usb-report.inc").write_text(bodies)
        binary = temp / "usb-report-gate"
        compile_result = subprocess.run(
            ["clang", "-std=c11", "-O1", "-g", "-Wall", "-Wextra", "-Werror",
             "-Wno-unused-parameter", "-fsanitize=address,undefined",
             f"-I{temp}", str(ROOT / "tests/gcu-qualification/usb-report-gate.c"),
             "-o", str(binary)], text=True, capture_output=True)
        if compile_result.returncode:
            raise RuntimeError(compile_result.stdout + compile_result.stderr)
        result = subprocess.run([str(binary)], text=True, capture_output=True)
        if result.returncode:
            raise RuntimeError(result.stdout + result.stderr)
    print(label, "callback SHA-256", hashlib.sha256(bodies.encode()).hexdigest())
    print(result.stdout, end="")
    return result.stdout


baseline = subprocess.check_output(
    ["git", "-C", str(LIBRARY), "show", f"{BASELINE}:{SOURCE}"], text=True)
current = (LIBRARY / SOURCE).read_text()
old_output = run("protected baseline", baseline)
new_output = run("current", current)
if old_output != new_output:
    raise SystemExit("USB callback behavior diverged from protected baseline; review before release")
