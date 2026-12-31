#!/usr/bin/env python3
"""Bound the 4810 RP2040 wake-source stack frames using its exact compile flags.

This measures compiler-reported frames, not runtime core stack high-water.
Pass the compile_commands.json from an isolated, full-option RP2040 build.
"""

import argparse
import hashlib
import json
from pathlib import Path
import shlex
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[3]
SOURCES = {
    "ns2_poweron_wake.c": {
        "cb_hoja_poweron_wake": 256,
        "power_source": 64,
    },
    "wake_radio.c": {
        "radio_probe_ns2_wake": 256,
        "hci_command": 128,
        "exchange": 128,
    },
}
CONSERVATIVE_TOTAL_LIMIT = 1024


def source_hash(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def compile_frames(entry, source_name, temporary):
    isolated = Path(entry["file"])
    canonical = ROOT / "rp2040" / "gcu_1" / source_name
    if source_hash(isolated) != source_hash(canonical):
        raise ValueError(f"{source_name}: isolated source differs from the current checkout")
    command = shlex.split(entry["command"])
    if Path(command[0]).name != "arm-none-eabi-gcc" or "-c" not in command or \
            "-mcpu=cortex-m0plus" not in command or "-O3" not in command or \
            "-DGCU_POWERON_WAKE_EARLY_RGB=1" not in command or \
            "-DHOJA_GCU_R4K_POWERON_WAKE=1" not in command:
        raise ValueError(f"{source_name}: expected target and wake options are absent")
    output = temporary / (source_name + ".o")
    if "-o" not in command:
        raise ValueError(f"{source_name}: missing compiler output path")
    command[command.index("-o") + 1] = str(output)
    if "-MF" in command:
        command[command.index("-MF") + 1] = str(output.with_suffix(".d"))
    command.append("-fstack-usage")
    subprocess.run(command, cwd=entry["directory"], check=True,
                   capture_output=True, text=True)
    frames = {}
    for line in output.with_suffix(".su").read_text().splitlines():
        location, size, *_ = line.split("\t")
        function = location.rsplit(":", 1)[-1].split(".", 1)[0]
        frames[function] = max(frames.get(function, 0), int(size))
    return frames


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compile-commands", required=True, type=Path)
    args = parser.parse_args()
    commands = json.loads(args.compile_commands.read_text())
    selected = {}
    for entry in commands:
        name = Path(entry["file"]).name
        if name in SOURCES:
            if name in selected:
                raise ValueError(f"Duplicate target compiler command for {name}")
            selected[name] = entry
    if set(selected) != set(SOURCES):
        raise ValueError(f"Missing target compiler commands: {set(SOURCES) - set(selected)}")
    conservative = 0
    with tempfile.TemporaryDirectory(prefix="leviathan-wake-stack-") as directory:
        for source, limits in SOURCES.items():
            frames = compile_frames(selected[source], source, Path(directory))
            for function, limit in limits.items():
                actual = frames.get(function)
                if actual is None or actual > limit:
                    raise ValueError(f"{source}:{function} frame {actual} exceeds {limit} B")
                print(f"{source}:{function} {actual} B / {limit} B")
            # This deliberately overcounts siblings. It is a local wake-path
            # budget, not a call-graph or whole-core stack proof.
            conservative += sum(frames.values())
    if conservative > CONSERVATIVE_TOTAL_LIMIT:
        raise ValueError(f"Wake-source frame sum {conservative} B exceeds "
                         f"{CONSERVATIVE_TOTAL_LIMIT} B")
    print(f"Wake-source frame sum {conservative} B / {CONSERVATIVE_TOTAL_LIMIT} B; "
          "runtime high-water remains unmeasured")


if __name__ == "__main__":
    main()
