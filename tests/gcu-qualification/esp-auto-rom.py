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
    parser.add_argument('--bridge-images', type=Path,
                        help='Also restore a disposable corrupted flash image with B005')
    args = parser.parse_args()
    wrapper = args.wrapper
    fixture = Path(__file__).with_name('ch340-loopback.py')
    with tempfile.TemporaryDirectory() as temporary:
        image = Path(temporary) / 'bridge.bin'
        data = bytearray(args.bridge_image.read_bytes())
        if args.bridge_images:
            data[0x10000:0x10020] = b'\xff' * 32
            data[0x11000:0x13000] = b'\xff' * 8192
        image.write_bytes(data)
        before = hashlib.sha256(image.read_bytes()).hexdigest()
        port = free_port()
        process = subprocess.Popen([
            str(args.emulator), '--config', str(args.config), '--log-color', 'never',
            '--chip', 'esp32', '--firmware', str(image), '--strap-mode', '0x02',
            '--uart-tcp', f'127.0.0.1:{port}', '--save-state'],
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
            if args.bridge_images:
                tail = ['write_flash', '--no-compress', '--flash_mode', 'keep',
                        '--flash_freq', 'keep', '--flash_size', 'keep']
                for offset, name in ((0x1000, 'bootloader.bin'),
                                     (0x8000, 'partition-table.bin'),
                                     (0x10000, 'hoja_hci_bridge.bin')):
                    tail.extend((hex(offset), str(args.bridge_images / name)))
                write = [*command[:-1], *tail]
                result = subprocess.run(write, capture_output=True, text=True, timeout=90)
                if result.returncode or result.stdout.count('Hash of data verified.') != 3:
                    raise AssertionError(result.stdout[-2000:] + result.stderr[-1000:])
                print('PASS disposable B005 restore verified in three regions')
        finally:
            if process.poll() is None:
                process.send_signal(signal.SIGINT)
            try:
                process.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.communicate()
        if args.bridge_images:
            restored = image.read_bytes()
            for offset, name in ((0x1000, 'bootloader.bin'),
                                 (0x8000, 'partition-table.bin'),
                                 (0x10000, 'hoja_hci_bridge.bin')):
                expected = (args.bridge_images / name).read_bytes()
                if restored[offset:offset + len(expected)] != expected:
                    raise AssertionError(f'Disposable flash readback differs: {name}')
            print('PASS disposable flash file matches verified B005 images')
        elif hashlib.sha256(image.read_bytes()).hexdigest() != before:
            raise AssertionError('Disposable flash image changed during ROM probe')
        else:
            print('PASS disposable ESP32 flash image unchanged')


if __name__ == '__main__':
    main()
