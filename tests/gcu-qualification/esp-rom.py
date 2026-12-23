#!/usr/bin/env python3
"""Exercise the real ESP32 ROM serial protocol using only a loopback emulator."""

import argparse
from pathlib import Path
import signal
import socket
import subprocess
import sys
import tempfile
import time


def available_port():
    with socket.socket() as endpoint:
        endpoint.bind(("127.0.0.1", 0))
        return endpoint.getsockname()[1]


def run_emulator(exe, config, image, *options, **kwargs):
    return subprocess.Popen([exe, "--config", str(config), "--log-color", "never",
                             "--chip", "esp32", "--firmware", str(image), *options],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, **kwargs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("emulator", type=Path)
    parser.add_argument("config", type=Path)
    parser.add_argument("original", type=Path)
    parser.add_argument("bridge_image", type=Path)
    parser.add_argument("--ch340-tools", type=Path, help="Test the packaged direct USB driver with USB fixtures")
    parser.add_argument("--exact-kit", action="store_true", help="Run the extracted kit's protected radio CLI")
    args = parser.parse_args()
    if args.exact_kit and not args.ch340_tools:
        parser.error("--exact-kit requires --ch340-tools from an extracted kit")
    with tempfile.TemporaryDirectory() as temporary:
        disposable = Path(temporary) / "corrupted.bin"
        image = bytearray(args.bridge_image.read_bytes())
        # Reproduce a power cut after erase and a partial application write.
        image[0x10000:0x10020] = b"\xff" * 32
        image[0x11000:0x13000] = b"\xff" * 8192
        disposable.write_bytes(image)
        port = available_port()
        emulator = run_emulator(args.emulator, args.config, disposable, "--strap-mode", "0x02",
                                "--uart-tcp", f"127.0.0.1:{port}", "--save-state")
        try:
            time.sleep(0.5)
            common = ["--chip", "esp32", "--no-stub", "--before", "no_reset", "--after", "no_reset"]
            if args.ch340_tools:
                fixture = Path(__file__).with_name("ch340-loopback.py")
                link = [sys.executable, "-E", "-s", "-B", str(fixture), str(args.ch340_tools), str(port)]
            else:
                link = [sys.executable, "-m", "esptool", "--port", f"socket://127.0.0.1:{port}"]
            if args.exact_kit:
                probe = link + ["--kit-recovery", "--probe"]
                write = link + ["--kit-recovery", "--write"]
            else:
                probe = link + common + ["flash_id"]
                write = link + common + ["write_flash", "--no-compress", "--flash_mode", "keep",
                                         "--flash_freq", "keep", "--flash_size", "keep"]
                for offset, name in [("0x1000", "bootloader.bin"), ("0x8000", "partition-table.bin"),
                                     ("0x10000", "ESP32.bin")]:
                    write.extend((offset, str(args.original / name)))
            detected = subprocess.check_output(probe, stderr=subprocess.STDOUT,
                                               timeout=20, text=True)
            print(detected.strip())
            assert "ESP32" in detected and "Detected flash size: 2MB" in detected
            result = subprocess.run(write, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    timeout=70, text=True)
            for line in result.stdout.replace("\r", "\n").splitlines():
                if not line.startswith("Writing at"):
                    print(line)
            assert result.returncode == 0 and result.stdout.count("Hash of data verified.") == 3
        finally:
            if emulator.poll() is None:
                emulator.send_signal(signal.SIGINT)
            try:
                output, _ = emulator.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                emulator.kill()
                output, _ = emulator.communicate()
            print(output.decode(errors="replace")[-2400:])
        restored = disposable.read_bytes()
        for offset, name in [(0x1000, "bootloader.bin"), (0x8000, "partition-table.bin"),
                             (0x10000, "ESP32.bin")]:
            expected = (args.original / name).read_bytes()
            assert restored[offset:offset + len(expected)] == expected, name
        boot = run_emulator(args.emulator, args.config, disposable, "--timeout", "3s")
        output, _ = boot.communicate(timeout=20)
        text = output.decode(errors="replace")
        print("\n".join(line for line in text.splitlines() if "app_main" in line))
        assert "HOJA config set to default OK." in text
        if args.exact_kit:
            print("PASS exact archived recovery CLI, USB entry point and bundled tools")
        print("PASS modeled partial migration to ESP ROM restore and exact original app startup")


if __name__ == "__main__":
    main()
