#!/usr/bin/env python3
"""Check queued host control against production WebUSB, profiles and flash."""

import pathlib
import subprocess
import sys
import tempfile


def run(binary: pathlib.Path, flash: pathlib.Path, commands: list[str]) -> list[list[bytes]]:
    result = subprocess.run(
        [str(binary), str(flash)], input="\n".join(commands) + "\n",
        text=True, capture_output=True, check=True,
    )
    groups: list[list[bytes]] = [[]]
    for line in result.stdout.splitlines():
        if line == ".":
            groups.append([])
        elif line.startswith(("b1", "b2")):
            groups[-1].append(bytes.fromhex(line))
    assert len(groups) == len(commands) + 1, (len(groups), len(commands))
    return groups[:-1]


def check(binary: pathlib.Path) -> None:
    with tempfile.TemporaryDirectory(prefix="gcu-host-control-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        commands = [
            "P 2 3", "T", "T", "T",  # Known HHL pair, unconfirmed ID 5 record.
            "R b2010100020202020202", "R b20101ff", "T", "R b101ff",
            "R b20102000202", "T", "R b10100",
            "R b201030003", "T", "R b10100",
            "R b2020100",  # Unsupported protocol version.
            "F 1", "R b20101ff", "T", "R b101ff",
        ]
        replies = run(binary, flash, commands)
        assert replies[4] == []  # No success acknowledgement before the task write.
        assert replies[5] == [bytes([0xB2, 1, 1, 2, 0xFF])]  # Busy, no write.
        assert replies[6] == [bytes([0xB2, 1, 1, 0, 0])]
        assert replies[7][0][:6] == bytes([0xB1, 1, 0, 1, 0, 0xFF])
        assert replies[8] == [] and replies[9] == [bytes([0xB2, 1, 2, 0, 0])]
        assert replies[10][0][12:17] == bytes([2, 2, 0, 0, 1])
        assert replies[11] == [] and replies[12] == [bytes([0xB2, 1, 3, 0, 0])]
        assert replies[13][0][12:17] == bytes([2, 2, 3, 0, 1])
        assert replies[14] == [bytes([0xB2, 1, 1, 1, 0])]
        assert replies[16] == [] and replies[17] == [bytes([0xB2, 1, 1, 3, 0xFF])]
        assert replies[18][0][4] == 0  # Failed write retains manual selection.
        reboot = run(binary, flash, ["C 2 3", "R b10100"])
        assert reboot[1][0][12:17] == bytes([2, 2, 3, 0, 1])
        address = reboot[1][0][6:12]
        unguarded = run(binary, flash, ["R b20101ff", "T", "R b2010100"])
        assert unguarded[2] == [bytes([0xB2, 1, 1, 1, 0])]
        wrong_select = (bytes([0xB2, 1, 1, 0, address[0] ^ 0xFF]) + address[1:]).hex()
        refused = run(binary, flash, ["R " + wrong_select, "T", "R b101ff"])
        assert refused[1] == [bytes([0xB2, 1, 1, 5, 0])]
        assert refused[2][0][4] == 0xFF
        guarded_select = (bytes([0xB2, 1, 1, 0]) + address).hex()
        selected = run(binary, flash, ["R " + guarded_select, "T", "R b101ff"])
        assert selected[1] == [bytes([0xB2, 1, 1, 0, 0])]
        assert selected[2][0][4] == 0
        clear = (bytes([0xB2, 1, 4, 0]) + address).hex()
        wrong = (bytes([0xB2, 1, 4, 0, address[0] ^ 0xFF]) + address[1:]).hex()
        rejected = run(binary, flash, ["R " + wrong, "T", "R b10100"])
        assert rejected[1] == [bytes([0xB2, 1, 4, 5, 0])]
        assert rejected[2][0][12:17] == bytes([2, 2, 3, 0, 1])
        failed_clear = run(binary, flash, ["F 1", "R " + clear, "T", "R b10100"])
        assert failed_clear[2] == [bytes([0xB2, 1, 4, 3, 0])]
        assert failed_clear[3][0][12:17] == bytes([2, 2, 3, 0, 1])
        cleared = run(binary, flash, ["R " + clear, "T", "R b10100",
                                      "R b2010400", "R b10100"])
        assert cleared[0] == []  # Still queued on the settings task.
        assert cleared[1] == [bytes([0xB2, 1, 4, 0, 0])]
        assert cleared[2][0][12:17] == bytes([0, 0, 3, 0, 0])
        assert cleared[3] == [bytes([0xB2, 1, 4, 1, 0])]  # Reject unguarded form.
        assert cleared[4] == cleared[2]
        after_restart = run(binary, flash, ["R b10100"])
        assert after_restart[0][0][12:17] == bytes([0, 0, 3, 0, 0])
        address = after_restart[0][0][6:12]
        guarded_profile = (bytes([0xB2, 1, 3, 0, 1]) + address).hex()
        wrong_profile = (bytes([0xB2, 1, 3, 0, 1, address[0] ^ 0xFF]) + address[1:]).hex()
        profile_replies = run(binary, flash, ["R " + wrong_profile, "T", "R b10100",
                                              "R " + guarded_profile, "T", "R b10100"])
        assert profile_replies[1] == [bytes([0xB2, 1, 3, 5, 0])]
        assert profile_replies[2][0][12:17] == bytes([0, 0, 3, 0, 0])
        assert profile_replies[4] == [bytes([0xB2, 1, 3, 0, 0])]
        assert profile_replies[5][0][12:17] == bytes([0, 0, 1, 0, 0])
        priority = (bytes([0xB2, 1, 5, 0, 2]) + address).hex()
        wrong_priority = (bytes([0xB2, 1, 5, 0, 2, address[0] ^ 0xFF]) + address[1:]).hex()
        before = profile_replies[5][0]
        rejected_priority = run(binary, flash, ["R " + wrong_priority, "T", "R b10100",
                                                 "F 1", "R " + priority, "T", "R b10100"])
        assert rejected_priority[1] == [bytes([0xB2, 1, 5, 5, 0])]
        assert rejected_priority[2][0] == before
        assert rejected_priority[5] == [bytes([0xB2, 1, 5, 3, 0])]
        assert rejected_priority[6][0] == before
        saved_priority = run(binary, flash, ["R " + priority, "T", "R b10100"])
        assert saved_priority[1] == [bytes([0xB2, 1, 5, 0, 0])]
        assert saved_priority[2][0][12:17] == bytes([0, 0, 1, 2, 0])
        assert run(binary, flash, ["R b10100"])[0][0] == saved_priority[2][0]

    print("PASS queued host controls, guarded profile/priority, failure retention and reboot")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-host-control.py <stateful-virtual-controller>")
    check(pathlib.Path(sys.argv[1]).resolve())
