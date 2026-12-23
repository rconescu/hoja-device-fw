#!/usr/bin/env python3
"""Reset the production settings/profile harness before and after durable acknowledgement."""

from pathlib import Path
import subprocess
import sys
import tempfile


def execute(board, flash, commands):
    running = subprocess.Popen([board, flash], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               text=True)
    responses = []
    try:
        for command in commands:
            running.stdin.write(command + "\n")
            running.stdin.flush()
            packets = []
            while True:
                line = running.stdout.readline().strip()
                if line == ".":
                    break
                assert line, command
                packets.append(bytes.fromhex(line))
            responses.append(packets)
    finally:
        running.kill()
        running.wait(timeout=5)
    return responses


def main():
    board = str(Path(sys.argv[1]).resolve())
    with tempfile.TemporaryDirectory() as directory:
        flash = str(Path(directory) / "simulated-flash")
        read = "R 0106"
        base = execute(board, flash, [read])[0][0]
        version, strength = base[4:6]
        updated = 42 if strength != 42 else 43
        update = f"R 02060200{version:02x}{updated:02x}"
        close = "R 020600ff"
        save = "R 0400ff"
        ack = bytes.fromhex("0400ff01")
        before = execute(board, flash, [update, close, save])
        assert not before[-1], "success was sent before flash storage"
        assert execute(board, flash, [read])[0][0][5] == strength
        after = execute(board, flash, [update, close, save, "T", "T", "T"])
        assert not after[2] and not after[3] and ack in after[4], after
        assert execute(board, flash, [read])[0][0][5] == updated
        print("PASS power cut before Save All commit retained old value; after durable ACK retained new value")


if __name__ == "__main__":
    main()
