#!/usr/bin/env python3
"""Owner-attended closed-case ESP32 ROM probe or B005 restoration.

The installed RP2040 application routes the USB cable to its onboard CH340
when it receives the manufacturer's baseband-upload command. The CH340's
DTR/RTS lines then select ESP32 ROM download mode. No board button is needed.
This route still requires a working RP2040 application to select the USB mux.
"""

import argparse
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import time


BACKUP_BY_VERSION = {
    1798120004: ('Private Before 1798360005', 1798120004),
    1798360005: ('Private Before 1798360005', 1798120004),
    # This snapshot was taken immediately before installing 0006. Its source
    # version is 0005, but the nine settings blocks were verified afterward.
    1798360006: ('Private Before 1798360006', 1798360005),
}


def checked_backup(root, version, snapshot, config_sizes):
    """Read only the owner snapshot for this installed application version."""
    if version not in BACKUP_BY_VERSION:
        raise ValueError('Unexpected RP2040 firmware')
    directory, source_version = BACKUP_BY_VERSION[version]
    backup = root / directory
    metadata = snapshot.verify_private_snapshot(backup, config_sizes)
    if metadata['rp2040'] != source_version or metadata['esp32'] != 0xB005:
        raise ValueError('Private backup firmware pair does not match this transition')
    return tuple((backup / f'block-{i}.bin').read_bytes() for i in range(9))


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def ch340_at_port(ch340, topology):
    matches = [device for device in ch340.devices()
               if (device.bus, tuple(device.port_numbers or ())) == topology]
    if len(matches) != 1 or len(ch340.devices()) != 1:
        raise ValueError('Expected only the GCU onboard CH340 on the original Mac port')
    return matches[0]


def wait_ch340(ch340, topology, seconds=15):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        try:
            return ch340_at_port(ch340, topology)
        except ValueError:
            time.sleep(0.2)
    raise ValueError('GCU onboard CH340 did not appear after baseband-update command')


def esptool_command(python, wrapper, kit, tail):
    return [str(python), '-E', '-s', '-B', str(wrapper), str(kit),
            '--chip', 'esp32', '--port', 'ch340://', '--baud', '115200',
            '--before', 'default_reset', '--after', 'no_reset', '--no-stub', *tail]


def code_fingerprints(kit):
    """Return only hashes of the official ROM code points, never raw ROM data."""
    module = load(Path(__file__).with_name('gcu-ns1-rom-fingerprint.py'),
                  'gcu_radio_rom_fingerprint')
    results = module.fingerprint(kit)
    if set(results) != set(module.ROM_POINTS) or any(
            not isinstance(digest, str) or len(digest) != 64 or
            any(char not in '0123456789abcdef' for char in digest)
            for digest in results.values()):
        raise ValueError('Incomplete or invalid ESP32 ROM code fingerprint')
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('plan', 'probe', 'fingerprint', 'install'))
    parser.add_argument('--root', required=True, type=Path)
    parser.add_argument('--boot-chord', action='store_true',
                        help='Use external ZR + Plus on USB startup instead of WebUSB ALTFLASH')
    args = parser.parse_args()
    if args.boot_chord and args.action == 'install':
        raise ValueError('External-button radio entry is read-only until separately qualified')
    root = args.root.resolve()
    kit = root / 'GCU-R4K-Recovery'
    package = root / 'GCU-R4K-Enhancement-Installed-Hotfix-1798360005'
    if kit.is_symlink() or package.is_symlink() or not kit.is_dir() or not package.is_dir():
        raise ValueError('Owner-local recovery kit or installer package is missing')
    preflight = load(package / 'tools/gcu-release-preflight.py', 'gcu_radio_preflight')
    manifest = json.loads((package / 'compatibility.json').read_text())
    preflight.verify_manifest(root, manifest)
    bridge = next(pair for pair in manifest['pairs']
                  if pair['name'] == 'installed-1798120004-b005')['esp32']
    if bridge['version'] != '0xB005':
        raise ValueError('Unexpected ESP32 restore target')
    images = [(segment['offset'], preflight.verified_file(root, segment['image']))
              for segment in bridge['segments']]
    if [offset for offset, _ in images] != [0x1000, 0x8000, 0x10000]:
        raise ValueError('Unexpected ESP32 flash layout')
    print('Verified B005 images, package and recovery kit; ESP32 write is not implied.')
    if args.action == 'plan':
        entry = ('physical R shoulder + Plus on USB startup' if args.boot_chord else
                 'normal GCU USB -> RP2040 ALTFLASH')
        print(f'Closed-case path: {entry} -> onboard CH340'
              ' -> ESP32 ROM. Return to normal mode requires an owner power cycle.')
        return
    if input('Are you present to power-cycle the GCU after the probe? Type READY: ').strip() != 'READY':
        raise ValueError('Canceled before switching USB to the radio')

    sys.path.insert(0, str(kit / 'tools'))
    from calibration import COMMAND, READ_CONFIG, READ_STATIC, StockUSB, read_block
    from ch340 import protocol_ch340 as ch340
    with StockUSB(('GCU 1',)) as pad:
        identity = read_block(pad, READ_STATIC, 0, 802)
        version = int.from_bytes(identity[704:708], 'little')
        if identity[:16].split(b'\0', 1)[0] != b'GCU 1' or version not in BACKUP_BY_VERSION:
            raise ValueError('Unexpected RP2040 firmware')
        topology = pad.device.bus, tuple(pad.device.port_numbers or ())
        if not topology[1]:
            raise ValueError('Use the original direct Mac USB port')
        first = tuple(read_block(pad, READ_CONFIG, i, size)
                      for i, size in enumerate(preflight.CONFIG_SIZES))
        if first != tuple(read_block(pad, READ_CONFIG, i, size)
                          for i, size in enumerate(preflight.CONFIG_SIZES)):
            raise ValueError('Configuration changed during preflight')
        if args.action == 'install':
            snapshot = load(package / 'tools/gcu-config-snapshot.py', 'gcu_radio_snapshot')
            saved = checked_backup(root, version, snapshot, preflight.CONFIG_SIZES)
            if first != saved:
                raise ValueError('Private nine-block backup differs from attached controller')
        print(f'RP2040 {version} and all nine blocks read; preparing onboard CH340.')
        if not args.boot_chord:
            pad.write(bytes((COMMAND, 0, 2)))
    if args.boot_chord:
        print('After starting the USB watch, unplug USB and hold the external '
              'GCU Power button until its Power LED is dark; then release Power. '
              'Unplugging alone can leave the battery-powered controller running. '
              'Hold the physical R shoulder (firmware ZR/RB) and Plus while '
              'reconnecting to the same Mac port. '
              'Keep both held until CH340 is detected. Keep the case closed.')
        if input('Type WATCH to start a 60-second USB watch; anything else cancels: ').strip() != 'WATCH':
            raise ValueError('Canceled before external-button radio probe')
    wait_ch340(ch340, topology, seconds=60 if args.boot_chord else 15)
    if args.boot_chord:
        print('Onboard CH340 detected. Release R shoulder and Plus.', flush=True)
    wrapper = package / 'tools/gcu-ch340-auto.py'
    python = kit / 'runtime/bin/python3.13'
    probe = subprocess.run(esptool_command(python, wrapper, kit, ['flash_id']),
                           capture_output=True, text=True, timeout=45)
    if probe.returncode or 'Detected flash size:' not in probe.stdout or \
            'Chip is ESP32' not in probe.stdout:
        print(probe.stdout[-1200:], file=sys.stderr)
        print(probe.stderr[-1200:], file=sys.stderr)
        raise ValueError('ESP32 ROM flash-ID probe did not pass; no flash write attempted')
    print('ESP32 ROM responded and identified its flash; no write in the probe.')
    if args.action == 'fingerprint':
        for name, digest in code_fingerprints(kit).items():
            print(f'{name}: SHA-256 {digest}')
        print('ROM code fingerprint complete; no pairing data or flash was written.')
    if args.action == 'install':
        if input('Restore the verified ESP32 0xB005 image set? Type WRITE ESP32 B005: ').strip() != 'WRITE ESP32 B005':
            print('Canceled before ESP32 flash write.')
        else:
            tail = ['write_flash', '--no-compress', '--flash_mode', 'keep',
                    '--flash_freq', 'keep', '--flash_size', 'keep']
            for offset, image in images:
                tail.extend((hex(offset), str(image)))
            result = subprocess.run(esptool_command(python, wrapper, kit, tail),
                                    capture_output=True, text=True, timeout=240)
            if result.returncode or result.stdout.count('Hash of data verified.') != 3:
                raise ValueError('ESP32 write failed or did not verify all three regions')
            print('All three ESP32 B005 regions passed esptool flash verification.')
    input('Hold the GCU Power button until it turns off, unplug USB, then reconnect'
          ' to the same Mac port holding A. Press Return when it appears as GCU 1. ')
    with StockUSB(('GCU 1',)) as pad:
        if (pad.device.bus, tuple(pad.device.port_numbers or ())) != topology:
            raise ValueError('GCU did not return on the original Mac port')
        identity = read_block(pad, READ_STATIC, 0, 802)
        if int.from_bytes(identity[704:708], 'little') != version:
            raise ValueError('RP2040 version changed during radio probe')
        if args.action == 'install':
            radio_data = read_block(pad, READ_STATIC, 6, 63)
            if int.from_bytes(radio_data[25:27], 'little') != 0xB005:
                raise ValueError('ESP32 did not report restored version 0xB005')
        after = tuple(read_block(pad, READ_CONFIG, i, size)
                      for i, size in enumerate(preflight.CONFIG_SIZES))
        if after != first:
            raise ValueError('Configuration changed during radio probe')
        print('Controller returned to normal USB; RP2040 and all nine blocks unchanged.')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        sys.exit(f'Closed-case radio operation stopped: {error}\n'
                 'If the cable now shows CH340, hold the external GCU Power button'
                 ' until off, unplug USB, then reconnect holding A. No case access is needed.')
