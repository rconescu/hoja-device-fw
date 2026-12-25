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


def only_reply(lines: list[str], requested_index: int = 0xFF) -> bytes:
    replies = [bytes.fromhex(line) for line in lines if line.startswith("b1")]
    replies = [reply for reply in replies if len(reply) == 17 and reply[5] == requested_index]
    assert len(replies) == 1, replies
    return replies[0]


def check(binary: pathlib.Path) -> None:
    with tempfile.TemporaryDirectory(prefix="gcu-host-capture-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        # Cut power after HHL has saved the pair but before the optional ID 5 write.
        cut = drive(binary, flash, "P 2 3\nT\nT\nU\nR b101fe\nR b101ff\n")
        assert "capture-status 1" in cut
        assert only_reply(cut, 0xFE)[6] == 1
        absent = only_reply(cut)
        assert absent[2] == 1
        reboot = drive(binary, flash, "C 2 3\nR b101ff\n")
        assert "pair-match 1" in reboot
        assert only_reply(reboot)[2] == 1

    with tempfile.TemporaryDirectory(prefix="gcu-host-capture-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        # A torn ID 5 write must not corrupt the already durable HHL pair.
        failed = drive(binary, flash, "P 2 3\nT\nT\nF 1\nT\nU\nR b101fe\nR b101ff\n")
        assert "capture-status 3" in failed
        assert only_reply(failed, 0xFE)[6] == 3
        torn = only_reply(failed)
        assert torn[2] == 1
        reboot = drive(binary, flash, "C 2 3\nR b101ff\n")
        assert "pair-match 1" in reboot
        assert only_reply(reboot)[2] == 1

    with tempfile.TemporaryDirectory(prefix="gcu-host-capture-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        complete = drive(binary, flash, "P 2 3\nT\nT\nT\nU\nR b101fe\nR b10100\n")
        assert "capture-status 2" in complete
        assert only_reply(complete, 0xFE)[6] == 2
        saved = only_reply(complete, 0)
        assert saved[:6] == bytes([0xB1, 1, 0, 1, 0xFF, 0])
        assert saved[6:12] == bytes([2] * 6)
        assert saved[12:17] == bytes(5)  # New pairing has no inferred console type or wake.
        assert bytes([3] * 16) not in saved  # Never return the Classic link key.
        reboot = drive(binary, flash, "C 2 3\nR b10100\n")
        assert "pair-match 1" in reboot
        assert only_reply(reboot, 0) == saved

    with tempfile.TemporaryDirectory(prefix="gcu-host-capture-") as temp:
        flash = pathlib.Path(temp) / "flash.bin"
        hhl_failed = drive(binary, flash, "P 2 3\nT\nF 1\nT\nT\nT\nU\nR b101fe\nR b101ff\n")
        assert "capture-status 4" in hhl_failed
        assert only_reply(hhl_failed, 0xFE)[6] == 4
        assert only_reply(hhl_failed)[2] == 1
        reboot = drive(binary, flash, "C 2 3\nR b101ff\n")
        assert "pair-match 0" in reboot
        assert only_reply(reboot)[2] == 1

    print("PASS deferred host capture, power cut, torn record and reboot")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-host-capture.py <stateful-virtual-controller>")
    check(pathlib.Path(sys.argv[1]).resolve())
