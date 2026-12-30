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
        assert neutral[0] == ["ba0100000fe402"]
        assert neutral[1] == [] and neutral[2] == ["ba010100000002"]
        assert neutral[3] == ["ba010000000002"]

        failed = run(binary, flash, ["F 1", "R ba010100000fe4", "T", "T", "T",
                                     "R ba0100"])
        assert failed[1] == []
        assert failed[4] == ["ba010102000002"]
        assert failed[5] == ["ba010000000002"]
        after_failure = run(binary, flash, ["R ba0100", "z 1 1 0"])
        assert after_failure[0] == ["ba010000000002"]
        assert after_failure[1] == ["startup-selected 0 2"]

        invalid = run(binary, flash, ["R ba010100001000", "R ba0100"])
        assert invalid[0] == ["ba010101000002"]
        assert invalid[1] == ["ba010000000002"]

        durable = pathlib.Path(directory) / "durable-chord.bin"
        first = run(binary, durable, ["R ba010100000fe4", "T", "z 2 1 0",
                                      "W", "T", "W", "R ba0100"])
        assert first[2] == ["startup-selected 1 1"]
        assert int(first[5][0].split()[1]) == int(first[3][0].split()[1]) + 1
        assert first[6] == ["ba0100000fe401"]
        same = run(binary, durable, ["R 070000", "z 2 1 0", "W", "T", "W"])
        assert bytes.fromhex(same[0][0])[4] == 1  # Power alone reloads last choice.
        assert same[1] == ["startup-selected 1 1"]
        assert same[2] == same[4] == ["writes 0"]  # Same chord does not wear flash.

        torn = pathlib.Path(directory) / "torn-chord.bin"
        run(binary, torn, ["R ba010100000fe4", "T"])
        interrupted = run(binary, torn, ["F 64", "z 4 1 0", "T", "T", "T"])
        assert interrupted[1] == ["startup-selected 1 2"]
        recovered = run(binary, torn, ["R 070000", "R ba0100"])
        assert bytes.fromhex(recovered[0][0])[4] == 0
        assert recovered[1] == ["ba0100000fe400"]

        missing = pathlib.Path(directory) / "missing-selected-profile.bin"
        run(binary, missing, ["R ba010100000fe4", "T", "z 4 1 0", "T"])
        raw = bytearray(missing.read_bytes())
        damaged = 0
        for offset in range(0, len(raw), 4096):
            if raw[offset:offset + 4] == b"HREC" and \
                    int.from_bytes(raw[offset + 4:offset + 6], "little") == 3:
                raw[offset + 20] ^= 1  # Invalidate the selected profile's CRC.
                damaged += 1
        assert damaged == 1
        missing.write_bytes(raw)
        fallback = run(binary, missing, ["R 070000", "R ba0100"])
        assert bytes.fromhex(fallback[0][0])[4] == 0
        assert fallback[1] == ["ba0100000fe400"]

        coexist = pathlib.Path(directory) / "hhl-flash.bin"
        hhl = run(binary, coexist, ["R ba010100000fe4", "T", "R 070101", "T",
                                    "T", "R ba0100", "R 040007ff", "T", "T",
                                    "R ba0100"])
        assert hhl[1] == ["ba0101000fe400"]
        assert hhl[4][0].startswith("070101040101")  # Manufacturer SWITCH.
        assert hhl[5] == ["ba0100000fe401"]
        assert hhl[6] == ["04000701"]  # Manufacturer SAVE_ALL.
        assert hhl[9] == ["ba0100000fe401"]

        capture_flash = pathlib.Path(directory) / "capture-chord.bin"
        capture = run(binary, capture_flash,
                      ["R ba0200", "R ba020100005000", "T", "R ba0200",
                       "R ba0100", "z 0 1 0", "W", "T", "W"])
        assert capture[0] == ["ba020000000000"]
        assert capture[1] == []
        assert capture[2] == ["ba020100500000"]
        assert capture[3] == ["ba020000500000"]
        assert capture[4] == ["ba010000000000"]  # Legacy reader cannot see the new selector.
        assert capture[5] == ["startup-selected 1 2"]
        assert int(capture[8][0].split()[1]) == int(capture[6][0].split()[1]) + 1
        capture_restart = run(binary, capture_flash,
                              ["R 070000", "R ba0200", "R ba010100000000"])
        assert bytes.fromhex(capture_restart[0][0])[4] == 2
        assert capture_restart[1] == ["ba020000500002"]
        assert capture_restart[2] == ["ba010101000002"]  # V1 edit cannot erase V2 selector.
        hhl_capture = run(binary, capture_flash,
                          ["R 040007ff", "T", "T", "R ba0200",
                           "R ba020100000000", "R ba0200"])
        assert hhl_capture[0] == ["04000701"]
        assert hhl_capture[3] == ["ba020000500002"]
        assert hhl_capture[4] == ["ba020101500002"]  # Stale compare cannot erase it.
        assert hhl_capture[5] == ["ba020000500002"]
    print("PASS production startup profile handler, restart and failed flash")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]))
