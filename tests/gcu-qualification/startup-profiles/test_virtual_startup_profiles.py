#!/usr/bin/env python3
"""Exercise the production WebUSB/profile handler and flash under fault injection."""

import pathlib
import subprocess
import sys
import tempfile


def run(binary: pathlib.Path, flash: pathlib.Path, commands: list[str]) -> list[list[str]]:
    result = subprocess.run([str(binary), str(flash)], input="\n".join(commands) + "\n",
                            text=True, capture_output=True, check=True)
    groups: list[list[str]] = [[]]
    for line in result.stdout.splitlines():
        if line == ".":
            groups.append([])
        else:
            groups[-1].append(line)
    assert len(groups) == len(commands) + 1, result.stdout
    return groups[:-1]


def main(binary: pathlib.Path) -> None:
    with tempfile.TemporaryDirectory(prefix="gcu-startup-profiles-") as directory:
        flash = pathlib.Path(directory) / "flash.bin"
        initial = run(binary, flash, ["R ba0100", "R ba010100000fe4", "R ba0100",
                                      "T", "R ba0100", "z 1 1 0", "z 2 1 0",
                                      "z 1 0 0", "z 1 1 1"])
        assert initial[0] == ["ba010000000000"]
        assert initial[1] == []  # No acknowledgement before durable write.
        assert initial[2] == ["ba0100010fe400"]  # Uncommitted read rejected.
        assert initial[3] == ["ba0101000fe400"]
        assert initial[4] == ["ba0100000fe400"]
        assert initial[5] == ["startup-selected 1 0"]
        assert initial[6] == ["startup-selected 1 1"]
        assert initial[7] == ["startup-selected 0 1"]
        assert initial[8] == ["startup-selected 0 1"]

        stale = run(binary, flash, ["R ba010100000000", "T", "R ba0100"])
        assert stale[0] == ["ba0101010fe400"]  # Stale expected value, no write.
        assert stale[2] == ["ba0100000fe400"]

        restarted = run(binary, flash, ["R ba0100", "z 4 1 0", "z 3 1 0",
                                        "R ba01010fe40000", "T", "R ba0100"])
        assert restarted[0] == ["ba0100000fe400"]
        assert restarted[1] == ["startup-selected 1 2"]
        assert restarted[2] == ["startup-selected 0 2"]
        assert restarted[3] == ["ba0101010fe402"]  # Temporary profile cannot be saved as default.
        assert restarted[5] == ["ba0100000fe402"]

        neutral = run(binary, flash, ["R ba0100", "R ba01010fe40000", "T",
                                      "R ba0100"])
        assert neutral[0] == ["ba0100000fe400"]
        assert neutral[1] == [] and neutral[2] == ["ba010100000000"]
        assert neutral[3] == ["ba010000000000"]

        failed = run(binary, flash, ["F 1", "R ba010100000fe4", "T", "T", "T",
                                     "R ba0100"])
        assert failed[1] == []
        assert failed[4] == ["ba010102000000"]
        assert failed[5] == ["ba010000000000"]
        after_failure = run(binary, flash, ["R ba0100", "z 1 1 0"])
        assert after_failure[0] == ["ba010000000000"]
        assert after_failure[1] == ["startup-selected 0 0"]

        invalid = run(binary, flash, ["R ba010100001000", "R ba0100"])
        assert invalid[0] == ["ba010101000000"]
        assert invalid[1] == ["ba010000000000"]

        coexist = pathlib.Path(directory) / "hhl-flash.bin"
        hhl = run(binary, coexist, ["R ba010100000fe4", "T", "R 070101", "T",
                                    "T", "R ba0100", "R 040007ff", "T", "T",
                                    "R ba0100"])
        assert hhl[1] == ["ba0101000fe400"]
        assert hhl[4][0].startswith("070101040101")  # Manufacturer SWITCH.
        assert hhl[5] == ["ba0100000fe401"]
        assert hhl[6] == ["04000701"]  # Manufacturer SAVE_ALL.
        assert hhl[9] == ["ba0100000fe401"]
    print("PASS production startup profile handler, restart and failed flash")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]))
