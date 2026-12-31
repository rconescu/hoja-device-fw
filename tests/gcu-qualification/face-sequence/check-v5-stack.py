#!/usr/bin/env python3
"""Check V5 macro stack frames using the RP2040 cross compiler."""

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "library/HOJA-LIB-RP2040/src/input/face_sequence_v5.c"
RUNTIME = ROOT / "library/HOJA-LIB-RP2040/src/input/face_sequence_v5_runtime.c"
LIMITS = {
    "validate_wire": 384,
    "valid_assignment": 128,
    "macro_v5_decode": 256,
    "macro_v5_read_legacy": 256,
    "macro_v5_player_configure": 384,
    "macro_v5_bank_configure": 128,
    "macro_v5_player_tick": 128,
    "macro_v5_bank_tick": 128,
    "face_sequence_v5_runtime_init": 256,
    "face_sequence_v5_runtime_apply": 128,
}


def main() -> int:
    compiler = shutil.which("arm-none-eabi-gcc")
    if compiler is None:
        print("arm-none-eabi-gcc is required for the V5 stack gate", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="leviathan-v5-stack-") as directory:
        frames = {}
        for source in (SOURCE, RUNTIME):
            obj = Path(directory) / (source.stem + ".o")
            subprocess.run([
                compiler, "-std=c11", "-mcpu=cortex-m0plus", "-mthumb", "-O3",
                "-fstack-usage", "-Wall", "-Wextra", "-Werror",
                "-DHOJA_GCU_R4K_FACE_SEQUENCE_V5=1",
                "-DHOJA_GCU_R4K_HOST_PROFILE=1",
                "-I", str(ROOT / "library/HOJA-LIB-RP2040/include"),
                "-I", str(ROOT / "rp2040/gcu_1"), "-c", str(source),
                "-o", str(obj),
            ], check=True)
            for line in obj.with_suffix(".su").read_text().splitlines():
                location, size, *_ = line.split("\t")
                name = location.rsplit(":", 1)[-1].split(".", 1)[0]
                if name in LIMITS:
                    frames[name] = int(size)
    if set(frames) != set(LIMITS):
        raise RuntimeError(f"Missing target stack data: {set(LIMITS) - set(frames)}")
    for name, limit in LIMITS.items():
        if frames[name] > limit:
            raise RuntimeError(f"{name}: {frames[name]} B exceeds {limit} B frame limit")
        print(f"{name}: {frames[name]} B / {limit} B frame limit")
    for caller in ("macro_v5_decode", "macro_v5_read_legacy"):
        call_chain = frames[caller] + frames["validate_wire"] + frames["valid_assignment"]
        if call_chain > 768:
            raise RuntimeError(f"{caller}: {call_chain} B exceeds 768 B decode path budget")
        print(f"{caller} validation path: {call_chain} B / 768 B budget")
    startup = frames["face_sequence_v5_runtime_init"] + frames["macro_v5_decode"] + \
        frames["validate_wire"] + frames["valid_assignment"]
    report = frames["face_sequence_v5_runtime_apply"] + \
        frames["macro_v5_bank_tick"] + frames["macro_v5_player_tick"]
    if startup > 896 or report > 256:
        raise RuntimeError(f"V5 path exceeded stack budget: startup={startup}, report={report}")
    print(f"V5 startup path: {startup} B / 896 B budget")
    print(f"V5 report path: {report} B / 256 B budget")
    return 0


if __name__ == "__main__":
    sys.exit(main())
