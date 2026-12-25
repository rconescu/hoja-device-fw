#!/usr/bin/env python3
"""Stateful production-settings fault test; run after build-virtual.sh."""

import pathlib
import subprocess
import sys
import tempfile


def drive(binary: pathlib.Path, flash: pathlib.Path, commands: str) -> list[str]:
    result = subprocess.run(
        [str(binary), str(flash)], input=commands, text=True,
        capture_output=True, check=True,
    )
    return result.stdout.splitlines()


def only_reply(lines: list[str]) -> bytes:
    replies = [bytes.fromhex(line) for line in lines if line.startswith("b1")]
    assert len(replies) == 1, replies
    assert len(replies[0]) == 17
    return replies[0]


def check(binary: pathlib.Path) -> None:
    with tempfile.TemporaryDirectory(prefix="gcu-host-capture-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        # Cut power after HHL has saved the pair but before the optional ID 5 write.
        absent = only_reply(drive(binary, flash, "P 2 3\nT\nT\nR b101ff\n"))
        assert absent[2] == 1
        reboot = drive(binary, flash, "C 2 3\nR b101ff\n")
        assert "pair-match 1" in reboot
        assert only_reply(reboot)[2] == 1

    with tempfile.TemporaryDirectory(prefix="gcu-host-capture-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        # A torn ID 5 write must not corrupt the already durable HHL pair.
        torn = only_reply(drive(binary, flash, "P 2 3\nT\nT\nF 1\nT\nR b101ff\n"))
        assert torn[2] == 1
        reboot = drive(binary, flash, "C 2 3\nR b101ff\n")
        assert "pair-match 1" in reboot
        assert only_reply(reboot)[2] == 1

    with tempfile.TemporaryDirectory(prefix="gcu-host-capture-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        saved = only_reply(drive(binary, flash, "P 2 3\nT\nT\nT\nR b10100\n"))
        assert saved[:6] == bytes([0xB1, 1, 0, 1, 0xFF, 0])
        assert saved[6:12] == bytes([2] * 6)
        assert saved[12:17] == bytes(5)  # New pairing has no inferred console type or wake.
        assert bytes([3] * 16) not in saved  # Never return the Classic link key.
        reboot = drive(binary, flash, "C 2 3\nR b10100\n")
        assert "pair-match 1" in reboot
        assert only_reply(reboot) == saved

    print("PASS deferred host capture, power cut, torn record and reboot")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-host-capture.py <stateful-virtual-controller>")
    check(pathlib.Path(sys.argv[1]).resolve())
