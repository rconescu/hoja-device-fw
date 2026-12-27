#!/usr/bin/env python3
"""Exercise packaged CH340 DTR/RTS reset against ESP32 ROM emulation.

The emulator starts with its download strap already selected. The USB fixture
checks actual esptool modem-control requests; it does not model the R4K mux or
electrical reset circuit. No physical controller or flash image is written.
"""

import argparse
import hashlib
from pathlib import Path
import signal
import socket
import subprocess
import sys
import tempfile
import time


def free_port():
    with socket.socket() as endpoint:
        endpoint.bind(('127.0.0.1', 0))
        return endpoint.getsockname()[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('emulator', type=Path)
    parser.add_argument('config', type=Path)
    parser.add_argument('bridge_image', type=Path)
    parser.add_argument('kit', type=Path)
    parser.add_argument('wrapper', type=Path)
    args = parser.parse_args()
    wrapper = args.wrapper
    fixture = Path(__file__).with_name('ch340-loopback.py')
    with tempfile.TemporaryDirectory() as temporary:
        image = Path(temporary) / 'bridge.bin'
        image.write_bytes(args.bridge_image.read_bytes())
        before = hashlib.sha256(image.read_bytes()).hexdigest()
        port = free_port()
        process = subprocess.Popen([
            str(args.emulator), '--config', str(args.config), '--log-color', 'never',
            '--chip', 'esp32', '--firmware', str(image), '--strap-mode', '0x02',
            '--uart-tcp', f'127.0.0.1:{port}'],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        try:
            time.sleep(0.5)
            command = [str(args.kit / 'runtime/bin/python3.13'), '-E', '-s', '-B',
                       str(fixture), str(args.kit / 'tools'), str(port),
                       '--auto-entry', str(wrapper), '--chip', 'esp32',
                       '--port', 'ch340://', '--baud', '115200', '--before',
                       'default_reset', '--after', 'no_reset', '--no-stub', 'flash_id']
            result = subprocess.run(command, capture_output=True, text=True, timeout=40)
            if result.returncode or 'Detected flash size:' not in result.stdout or \
                    'auto modem controls:' not in result.stdout:
                raise AssertionError(result.stdout[-2000:] + result.stderr[-1000:])
            print('PASS CH340 auto-reset requests and ESP32 ROM flash ID')
        finally:
            if process.poll() is None:
                process.send_signal(signal.SIGINT)
            try:
                process.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.communicate()
        if hashlib.sha256(image.read_bytes()).hexdigest() != before:
            raise AssertionError('Disposable flash image changed during ROM probe')
        print('PASS disposable ESP32 flash image unchanged')


if __name__ == '__main__':
    main()
