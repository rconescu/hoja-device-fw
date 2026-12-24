#!/usr/bin/env python3
"""Run the ESP32 interval bench in esp-emu and verify all HCI controls."""

import argparse
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("emulator", type=Path)
    parser.add_argument("image", type=Path)
    parser.add_argument("log", type=Path)
    parser.add_argument("--mode", required=True, choices=("btdm", "ble"))
    args = parser.parse_args()

    with TemporaryDirectory() as work, args.log.open("wb") as log:
        config = Path(work) / "settings.json"
        config.write_text('{"autoupdate": false}\n')
        try:
            result = subprocess.run([
                str(args.emulator.resolve(strict=True)), "--chip", "esp32",
                "--firmware", str(args.image.resolve(strict=True)), "--config", str(config),
            ], stdout=log, stderr=subprocess.STDOUT, timeout=12)
            if result.returncode != 0:
                parser.exit(1, f"The emulator exited with {result.returncode}. See {args.log}\n")
        except subprocess.TimeoutExpired:
            pass  # The firmware stops after one matrix. The simulated CPU keeps running.

    transcript = args.log.read_text(errors="replace").replace("\r", "")
    for line in transcript.splitlines():
        if line.startswith("GCU-INTERVAL "):
            print(line)
    measured = re.findall(r"^GCU-INTERVAL initiator_us=(\d+) status=(-?\d+)$", transcript, re.MULTILINE)
    cancels = re.findall(r"^GCU-INTERVAL cancel_status=(-?\d+)$", transcript, re.MULTILINE)
    mode = 3 if args.mode == "btdm" else 1
    controls = [("15000", "0"), ("7500", "0")]
    valid = (
        len(measured) == 4 and measured[:2] == controls and measured[-1] == controls[0]
        and measured[2] in (("5000", "0"), ("5000", "18"))
        and cancels == ["0"] * sum(status == "0" for _, status in measured)
        and f"GCU-INTERVAL controller_mode={mode} qualification=valid" in transcript
        and "Guru Meditation" not in transcript
    )
    if not valid:
        parser.exit(1, f"The emulated command matrix was inconclusive. See {args.log}\n")


if __name__ == "__main__":
    main()
