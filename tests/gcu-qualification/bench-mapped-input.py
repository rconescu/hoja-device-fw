#!/usr/bin/env python3
"""Compare production mapper host cost with optional turbo and V4 macros.

This virtual RP2040 fixture measures only mapper_get_input(). Its host clock,
synthetic inputs and mocked transport cannot establish physical input latency.
"""

import os
from pathlib import Path
import re
import statistics
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "tests/gcu-qualification/build-virtual.sh"
RESULT = re.compile(
    r"mapped_host_ns min=(\d+) median=(\d+) p95=(\d+) p99=(\d+) "
    r"max=(\d+) samples=(\d+) sink=(\d+)"
)


def main():
    with tempfile.TemporaryDirectory(prefix="leviathan-mapped-input-") as directory:
        scratch = Path(directory)
        variants = {
            "base": {},
            "turbo_v4": {"GCU_VIRTUAL_TURBO": "1", "GCU_VIRTUAL_FACE_SEQUENCE": "1"},
        }
        binaries = {}
        for name, options in variants.items():
            env = os.environ.copy()
            env.update(GCU_VIRTUAL_MAPPER="1", GCU_VIRTUAL_MAPPER_BENCH="1",
                       GCU_VIRTUAL_SANITIZER="none")
            env.update(options)
            binary = scratch / name
            subprocess.run(["sh", str(BUILD), str(binary)], cwd=ROOT, env=env,
                           check=True, capture_output=True, text=True)
            binaries[name] = binary

        measurements = {name: [] for name in variants}
        sinks = set()
        for repeat in range(5):
            for name, binary in binaries.items():
                result = subprocess.run([str(binary), str(scratch / f"{name}-{repeat}.bin")],
                                        cwd=ROOT, input="!\n", check=True,
                                        capture_output=True, text=True)
                match = RESULT.search(result.stdout)
                if not match:
                    raise ValueError(f"{name}: missing mapper result")
                minimum, median, p95, p99, worst, samples, sink = map(int, match.groups())
                if samples != 16384 or not sink or not minimum <= median <= p95 <= p99 <= worst:
                    raise ValueError(f"{name}: invalid benchmark fixture or distribution")
                sinks.add(sink)
                measurements[name].append((median, p95, p99, worst))
        if len(sinks) != 1:
            raise ValueError("base and automation produced different mapped inputs")
        for name, rows in measurements.items():
            mid = [row[0] for row in rows]
            print(f"{name}: median-of-medians={statistics.median(mid):g} host ns; "
                  f"run-medians={mid}; p95={[row[1] for row in rows]}; "
                  f"p99={[row[2] for row in rows]}; worst={[row[3] for row in rows]}")
        print("Fixture output matched; host timing excludes acquisition, serialization, "
              "USB/Bluetooth delivery and console latency.")


if __name__ == "__main__":
    main()
