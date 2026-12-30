#!/usr/bin/env python3
"""GCU-R4K RP2040-only update through the existing HOJA USB bootloader.

The default probe enters and exits update mode without changing flash. Install
requires an explicit local confirmation and writes only the application slot.
The immutable ROM and the existing HOJA bootloader are never written here.
"""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import struct
import sys
import time


FLASH_BASE = 0x10000000
FLASH_SIZE = 0x100000
BOOT_SIZE = 0x8000
APP_OFFSET = 0x8000
STAGE_OFFSET = 0xEF000
TOP_OFFSET = 0xF0000
SECTOR = 4096
MAGIC = 0x431FD10B
LAYOUT = (1, FLASH_SIZE, BOOT_SIZE, 0, APP_OFFSET, STAGE_OFFSET, TOP_OFFSET)
SOURCE_PAIR = "installed-1798120004-b005"
TARGET_PAIR = "experimental-installed-hotfix-1798360005-b005"
SOURCE_VERSION = 1798120004
TARGET_VERSION = 1798360005
PACKAGE_DIR = "GCU-R4K-Enhancement-Installed-Hotfix-1798360005"
CANDIDATE_DIR = "GCU-R4K-Installed-Hotfix-1798360005"
EXPECTED_UF2 = "d05dbd061eea7fcfa8e5f77dcaeca3f10632780e7209f4f199e691ff3792acf0"
EXPECTED_BIN = "e8c1887cdd2eda86d86fe25ceb5657ff6fcfddc243b9023aaa9b047bfa34bcb7"
EXPECTED_INSTALLED_BOOT = "ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48"
PRIVATE_BEFORE = "Private Before 1798360005"
CANDIDATE_UF2_NAME = "gcu_r4k.uf2"
CANDIDATE_BIN_NAME = "gcu_r4k.bin"
EXPECTED_EMBEDDED_BOOT = None


def select_release(name):
    """Select only a reviewed, hash-pinned closed-case application transition."""
    if name == "installed-hotfix-1798360005":
        return
    if name not in ("wake-repair-1798360006", "wake-grip-diagnostic-1798534800",
                    "wake-grip-diagnostic-1798534801", "wake-grip-diagnostic-1798534802",
                    "wake-grip-diagnostic-1798534803", "wake-grip-diagnostic-1798534804",
                    "wake-grip-diagnostic-1798534805"):
        raise ValueError("Unknown reviewed application transition")
    global SOURCE_PAIR, TARGET_PAIR, SOURCE_VERSION, TARGET_VERSION
    global PACKAGE_DIR, CANDIDATE_DIR, EXPECTED_UF2, EXPECTED_BIN, PRIVATE_BEFORE
    global CANDIDATE_UF2_NAME, CANDIDATE_BIN_NAME, EXPECTED_EMBEDDED_BOOT
    if name == "wake-grip-diagnostic-1798534805":
        SOURCE_PAIR = "wake-grip-diagnostic-1798534803-b005"
        TARGET_PAIR = "wake-grip-diagnostic-1798534805-b005"
        SOURCE_VERSION = 1798534803
        TARGET_VERSION = 1798534805
        PACKAGE_DIR = "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534805"
        CANDIDATE_DIR = "GCU-R4K-Wake-Grip-Diagnostic-1798534805"
        CANDIDATE_UF2_NAME = "gcu_1-diagnostic.uf2"
        CANDIDATE_BIN_NAME = "gcu_1-diagnostic.bin"
        EXPECTED_UF2 = "da95f13a75f6adba4b39bc4a8ca8e8d025f4f2023def73ffd461335b6523744f"
        EXPECTED_BIN = "05bc299578a281ddb9bce6633e68f1391b6a089ac8de6aa487155690d5df84b6"
        EXPECTED_EMBEDDED_BOOT = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
        PRIVATE_BEFORE = "Private Before 1798534805"
        return
    if name == "wake-grip-diagnostic-1798534804":
        SOURCE_PAIR = "wake-grip-diagnostic-1798534803-b005"
        TARGET_PAIR = "wake-grip-diagnostic-1798534804-b005"
        SOURCE_VERSION = 1798534803
        TARGET_VERSION = 1798534804
        PACKAGE_DIR = "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534804"
        CANDIDATE_DIR = "GCU-R4K-Wake-Grip-Diagnostic-1798534804"
        CANDIDATE_UF2_NAME = "gcu_1-diagnostic.uf2"
        CANDIDATE_BIN_NAME = "gcu_1-diagnostic.bin"
        EXPECTED_UF2 = "9ce9791a97ed9d029a32994502819582bd7c7409793df6384bcc82e1ed2fa3d3"
        EXPECTED_BIN = "c086503763a016cf85ca41ec79ccdf1e6c5e96735fa66728ae715b8aa4cdbf9c"
        EXPECTED_EMBEDDED_BOOT = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
        PRIVATE_BEFORE = "Private Before 1798534804"
        return
    if name == "wake-grip-diagnostic-1798534803":
        SOURCE_PAIR = "wake-grip-diagnostic-1798534802-b005"
        TARGET_PAIR = "wake-grip-diagnostic-1798534803-b005"
        SOURCE_VERSION = 1798534802
        TARGET_VERSION = 1798534803
        PACKAGE_DIR = "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534803"
        CANDIDATE_DIR = "GCU-R4K-Wake-Grip-Diagnostic-1798534803"
        CANDIDATE_UF2_NAME = "gcu_1-diagnostic.uf2"
        CANDIDATE_BIN_NAME = "gcu_1-diagnostic.bin"
        EXPECTED_UF2 = "4b3aea284c20a4f4bdd3c340f4842b7b342c8fcea63053398192cfb2e125f12a"
        EXPECTED_BIN = "c460002453444a1e802d264427c33b4eec197332516dba86fa24a15032379da0"
        EXPECTED_EMBEDDED_BOOT = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
        PRIVATE_BEFORE = "Private Before 1798534803"
        return
    if name == "wake-grip-diagnostic-1798534802":
        SOURCE_PAIR = "wake-grip-diagnostic-1798534801-b005"
        TARGET_PAIR = "wake-grip-diagnostic-1798534802-b005"
        SOURCE_VERSION = 1798534801
        TARGET_VERSION = 1798534802
        PACKAGE_DIR = "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534802"
        CANDIDATE_DIR = "GCU-R4K-Wake-Grip-Diagnostic-1798534802"
        CANDIDATE_UF2_NAME = "gcu_1-diagnostic.uf2"
        CANDIDATE_BIN_NAME = "gcu_1-diagnostic.bin"
        EXPECTED_UF2 = "e05ba3c7bffbb133f37ba55c517cd584fe37074e786e8f547af1c31842d77430"
        EXPECTED_BIN = "16f6a0513454ea4c2f00e177056e926b30ae1165efd7d2928d684a2e224a1d60"
        EXPECTED_EMBEDDED_BOOT = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
        PRIVATE_BEFORE = "Private Before 1798534802"
        return
    if name == "wake-grip-diagnostic-1798534801":
        SOURCE_PAIR = "wake-grip-diagnostic-1798534800-b005"
        TARGET_PAIR = "wake-grip-diagnostic-1798534801-b005"
        SOURCE_VERSION = 1798534800
        TARGET_VERSION = 1798534801
        PACKAGE_DIR = "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534801"
        CANDIDATE_DIR = "GCU-R4K-Wake-Grip-Diagnostic-1798534801"
        CANDIDATE_UF2_NAME = "gcu_1-diagnostic.uf2"
        CANDIDATE_BIN_NAME = "gcu_1-diagnostic.bin"
        EXPECTED_UF2 = "0193b1597d06a5d49452551fe837f63f70da9608ea378d73635b93cd9d6b4abe"
        EXPECTED_BIN = "e1d2d4731e1829f898095ff9520bdd82a104233239a39f27def7508bda957241"
        EXPECTED_EMBEDDED_BOOT = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
        PRIVATE_BEFORE = "Private Before 1798534801"
        return
    if name == "wake-grip-diagnostic-1798534800":
        SOURCE_PAIR = "wake-repair-1798360006-b005"
        TARGET_PAIR = "wake-grip-diagnostic-1798534800-b005"
        SOURCE_VERSION = 1798360006
        TARGET_VERSION = 1798534800
        PACKAGE_DIR = "GCU-R4K-Enhancement-Wake-Grip-Diagnostic-1798534800"
        CANDIDATE_DIR = "GCU-R4K-Wake-Grip-Diagnostic-1798534800"
        CANDIDATE_UF2_NAME = "gcu_1-diagnostic.uf2"
        CANDIDATE_BIN_NAME = "gcu_1-diagnostic.bin"
        EXPECTED_UF2 = "de64396309d7128d81a064587e28f68a280cbc7d62d79d7ddfd1a0cf5feeacfb"
        EXPECTED_BIN = "0cab7283f76a956814d770b595e28108c7faffe7e76fd5b2e4f379ef9a2ff65f"
        EXPECTED_EMBEDDED_BOOT = "8a401d3c0d427f4e4da4a61cbf46ff6afa8999a06328a07ed39986daa1e82f3a"
        PRIVATE_BEFORE = "Private Before 1798534800"
        return
    SOURCE_PAIR = "experimental-installed-hotfix-1798360005-b005"
    TARGET_PAIR = "wake-repair-1798360006-b005"
    SOURCE_VERSION = 1798360005
    TARGET_VERSION = 1798360006
    PACKAGE_DIR = "GCU-R4K-Enhancement-Wake-Repair-1798360006"
    CANDIDATE_DIR = "GCU-R4K-Wake-Repair-1798360006"
    EXPECTED_UF2 = "7a74f7167fe5a240d31a40ed71ff6248326d05764e0149f683b098dd4b7d9c5a"
    EXPECTED_BIN = "efa91b414f38462d0e13ed3359a640847830919ac91a84c0953a99b6956cdbb8"
    PRIVATE_BEFORE = "Private Before 1798360006"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def verify_installed_bootloader(boot):
    if len(boot) != BOOT_SIZE or digest(boot) != EXPECTED_INSTALLED_BOOT:
        raise ValueError("Attached HOJA bootloader differs from the preserved installed image")


def load_local(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def safe_file(path, expected):
    if path.is_symlink() or not path.is_file() or digest(path.read_bytes()) != expected:
        raise ValueError(f"Image integrity failed: {path.name}")
    return path.read_bytes()


def private_file(path, data):
    if path.exists() or path.is_symlink() or path.parent.is_symlink():
        raise ValueError("Private installation receipt already exists")
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(descriptor, 'wb') as file:
            file.write(data)
            file.flush()
            os.fsync(file.fileno())
        if path.read_bytes() != data:
            raise ValueError("Private installation receipt failed disk readback")
    except BaseException:
        path.unlink(missing_ok=True)
        raise


def save_receipt(root, topology, boot, top):
    directory = root / PRIVATE_BEFORE
    if directory.is_symlink() or not directory.is_dir() or directory.stat().st_mode & 0o077:
        raise ValueError("Fresh private configuration directory is absent or accessible to others")
    if (directory / 'closed-shell-receipt.json').exists() or (directory / 'top.bin').exists():
        raise ValueError("An installation receipt already exists; review it before retrying")
    private_file(directory / 'top.bin', top)
    receipt = {
        'schema': 1, 'source_pair': SOURCE_PAIR, 'target_pair': TARGET_PAIR,
        'usb_bus': topology[0], 'usb_ports': list(topology[1]),
        'bootloader_sha256': digest(boot), 'private_top_sha256': digest(top),
        'candidate_bin_sha256': EXPECTED_BIN,
    }
    private_file(directory / 'closed-shell-receipt.json',
                 (json.dumps(receipt, indent=2) + '\n').encode())
    return receipt


def load_receipt(root):
    directory = root / PRIVATE_BEFORE
    path = directory / 'closed-shell-receipt.json'
    top = directory / 'top.bin'
    if directory.is_symlink() or path.is_symlink() or top.is_symlink() or \
            directory.stat().st_mode & 0o077 or not path.is_file() or not top.is_file():
        raise ValueError("Verified private installation receipt is missing")
    receipt = json.loads(path.read_text())
    if receipt.get('schema') != 1 or receipt.get('source_pair') != SOURCE_PAIR or \
            receipt.get('target_pair') != TARGET_PAIR or \
            receipt.get('candidate_bin_sha256') != EXPECTED_BIN or \
            len(top.read_bytes()) != FLASH_SIZE - TOP_OFFSET or \
            digest(top.read_bytes()) != receipt.get('private_top_sha256'):
        raise ValueError("Private installation receipt failed integrity checks")
    bus, ports = receipt.get('usb_bus'), receipt.get('usb_ports')
    if type(bus) is not int or type(ports) is not list or not ports or \
            any(type(port) is not int for port in ports):
        raise ValueError("Invalid original USB port in installation receipt")
    return receipt, (bus, tuple(ports))


def candidate_image(root):
    directory = root / CANDIDATE_DIR
    info = directory / "candidate.json"
    if directory.is_symlink() or info.is_symlink():
        raise ValueError("Candidate path must not be a symlink")
    meta = json.loads(info.read_text())
    if (meta.get("hardware"), meta.get("rp2040_version"), meta.get("esp32_version")) != \
            ("GCU-R4K", TARGET_VERSION, "0xB005"):
        raise ValueError("Unexpected candidate identity")
    if (meta.get("rp2040_uf2_sha256"), meta.get("rp2040_bin_sha256")) != \
            (EXPECTED_UF2, EXPECTED_BIN):
        raise ValueError("Candidate hashes differ from the reviewed build")
    uf2 = safe_file(directory / CANDIDATE_UF2_NAME, meta["rp2040_uf2_sha256"])
    binary = safe_file(directory / CANDIDATE_BIN_NAME, meta["rp2040_bin_sha256"])
    if not BOOT_SIZE + SECTOR <= len(binary) < STAGE_OFFSET or len(uf2) % 512:
        raise ValueError("Candidate image is outside the application flash range")
    # Reject a mislabeled BIN. Every UF2 payload must match the exact BIN.
    chunks = {}
    for index in range(0, len(uf2), 512):
        block = uf2[index:index + 512]
        start0, start1, flags, address, length, number, total, family = struct.unpack_from('<8I', block)
        if ((start0, start1) != (0x0A324655, 0x9E5D5157) or
                struct.unpack_from('<I', block, 508)[0] != 0x0AB16F30 or
                not flags & 0x2000 or flags & 0x1 or length != 256 or
                total != len(uf2) // 512 or number != index // 512 or
                family != 0xE48BFF56 or address != FLASH_BASE + number * 256 or
                address - FLASH_BASE >= len(binary)):
            raise ValueError("Invalid or noncontiguous RP2040 UF2")
        chunks[number] = block[32:288]
    if b''.join(chunks[i] for i in range(len(chunks)))[:len(binary)] != binary:
        raise ValueError("UF2 and BIN contents differ")
    if EXPECTED_EMBEDDED_BOOT is not None and digest(binary[:BOOT_SIZE]) != EXPECTED_EMBEDDED_BOOT:
        raise ValueError("Embedded bootloader differs from the reviewed diagnostic build")
    return binary[APP_OFFSET:]


class HojaLink:
    def __init__(self, device):
        import usb.util
        self.device = device
        interfaces = [interface for interface in device.get_active_configuration()
                      if interface.bInterfaceClass == 0xFF and interface.bInterfaceNumber == 0
                      and {ep.bEndpointAddress for ep in interface} == {0x01, 0x81}]
        if len(interfaces) != 1:
            raise ValueError("Unexpected HOJA update USB interface")
        usb.util.claim_interface(device, 0)
        self.token = 1

    def close(self):
        import usb.util
        usb.util.dispose_resources(self.device)

    def out(self, data):
        if self.device.write(0x01, data, timeout=5000) != len(data):
            raise ValueError("Short HOJA update write")

    def incoming(self, size):
        return bytes(self.device.read(0x81, size, timeout=5000))

    def command(self, opcode, address=0, length=0, data=None):
        transferred = length if opcode == 0x84 else len(data) if data is not None else 0
        args = (struct.pack('<III', 0, 0x20042000, length) if opcode == 0x02
                else struct.pack('<II', address, length)).ljust(16, b'\0')
        packet = struct.pack('<IIBBHI', MAGIC, self.token, opcode,
                             12 if opcode == 0x02 else 8, 0, transferred) + args
        self.token += 1
        self.out(packet)
        if opcode == 0x84:
            result = bytearray()
            while len(result) < length:
                part = self.incoming(length - len(result))
                if not part:
                    raise ValueError("Short HOJA update read")
                result.extend(part)
            self.out(b'')  # The bootloader requires a zero-length OUT acknowledgement.
            return bytes(result)
        if data is not None:
            self.out(data)
        if self.incoming(64):
            raise ValueError("Unexpected HOJA update acknowledgement data")
        return b''

    def read(self, offset, length):
        if offset % SECTOR or length % SECTOR or offset < 0 or offset + length > FLASH_SIZE:
            raise ValueError("Unaligned HOJA read")
        return b''.join(self.command(0x84, FLASH_BASE + at, SECTOR)
                        for at in range(offset, offset + length, SECTOR))

    def write_app(self, app):
        if not app or len(app) > STAGE_OFFSET - APP_OFFSET:
            raise ValueError("Application does not fit the protected slot")
        padded = app + b'\xff' * (-len(app) % SECTOR)
        if APP_OFFSET + len(padded) > STAGE_OFFSET:
            raise ValueError("Application crosses the stage header")
        for off in range(0, len(padded), SECTOR):
            address = FLASH_BASE + APP_OFFSET + off
            block = padded[off:off + SECTOR]
            self.command(0x03, address, SECTOR)
            self.command(0x05, address, SECTOR, block)
            if self.command(0x84, address, SECTOR) != block:
                raise ValueError(f"Application readback failed at 0x{APP_OFFSET + off:05x}")
        if self.read(APP_OFFSET, len(padded)) != padded:
            raise ValueError("Complete application readback failed")

    def reboot(self):
        self.command(0x02, 0, 100)


def update_device(backend, topology):
    import usb.core
    devices = [d for d in usb.core.find(find_all=True, idVendor=0x2E8A,
                                        idProduct=0x10C6, backend=backend)
               if d.product == "GCU 1 Update" and d.manufacturer == "Hand Held Legend"]
    if len(devices) != 1 or (devices[0].bus, tuple(devices[0].port_numbers or ())) != topology:
        raise ValueError("Expected one GCU 1 Update on the original Mac USB port")
    raw = bytes(devices[0].ctrl_transfer(0xC1, 0x49, 0, 0, 28, timeout=1000))
    if len(raw) != 28 or struct.unpack('<B3xIIIIII', raw) != LAYOUT:
        raise ValueError("HOJA update flash layout does not match GCU-R4K")
    return devices[0]


def expected_postinstall_blocks(before_blocks):
    """Account only for the reviewed 4805 RAM-only idle-policy marker.

    The source 4803 configuration has a blank 11-byte extension. Target 4805
    fills that space in RAM to advertise the default five-minute LED idle
    policy, without committing it to flash. Every other byte still must match.
    """
    expected = list(before_blocks)
    if TARGET_VERSION == 1798534805 and len(expected) == 9 and len(expected[0]) == 64:
        old = expected[0]
        blank = old[53:64]
        if blank in (bytes(11), bytes([0xFF]) * 11):
            seconds = 300
            check = seconds ^ 0xFFFF
            marker = b'GID1' + bytes((seconds & 0xFF, seconds >> 8,
                                       check & 0xFF, check >> 8, 0, 0, 0))
            expected[0] = old[:53] + marker
    return tuple(expected)


def wait_device(backend, topology, timeout=15):
    import usb.core
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        try:
            return update_device(backend, topology)
        except (ValueError, usb.core.USBError):
            time.sleep(0.2)
    raise ValueError("GCU 1 Update did not appear on the same USB port")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('probe', 'install', 'resume'))
    parser.add_argument('--release', default='installed-hotfix-1798360005',
                        choices=('installed-hotfix-1798360005', 'wake-repair-1798360006',
                                 'wake-grip-diagnostic-1798534800',
                                 'wake-grip-diagnostic-1798534801',
                                 'wake-grip-diagnostic-1798534802',
                                 'wake-grip-diagnostic-1798534803',
                                 'wake-grip-diagnostic-1798534804',
                                 'wake-grip-diagnostic-1798534805'))
    parser.add_argument('--root', required=True, type=Path,
                        help='Owner-local folder containing candidate, recovery kit and installer')
    args = parser.parse_args()
    select_release(args.release)
    root = args.root.resolve()
    package = root / PACKAGE_DIR
    kit = root / 'GCU-R4K-Recovery'
    if package.is_symlink() or kit.is_symlink() or not package.is_dir() or not kit.is_dir():
        raise ValueError("Missing owner-local installation or recovery package")
    preflight = load_local('gcu_preflight_closed', package / 'tools/gcu-release-preflight.py')
    manifest = json.loads((package / 'compatibility.json').read_text())
    preflight.verify_manifest(root, manifest)
    app = candidate_image(root)
    sys.path.insert(0, str(kit / 'tools'))
    from calibration import COMMAND, StockUSB
    from ch340.protocol_ch340 import usb_backend
    if args.action == 'resume':
        receipt, topology = load_receipt(root)
        snapshot = load_local('gcu_snapshot_closed', package / 'tools/gcu-config-snapshot.py')
        snapshot.verify_private_snapshot(root / PRIVATE_BEFORE, preflight.CONFIG_SIZES)
        before_blocks = tuple((root / PRIVATE_BEFORE / f'block-{i}.bin').read_bytes()
                              for i in range(9))
        if input('Resume the same RP2040 application install from HOJA update mode? Type RESUME: ').strip() != 'RESUME':
            raise ValueError('Canceled before any resumed flash write')
    else:
        before_version, before_radio, before_blocks = preflight.read_device_snapshot(root, manifest, SOURCE_PAIR)
        before_blocks = tuple(before_blocks)
        if (before_version, before_radio) != (SOURCE_VERSION, 0xB005):
            raise ValueError("Installed firmware pair changed")
        if args.action == 'install':
            snapshot = load_local('gcu_snapshot_closed', package / 'tools/gcu-config-snapshot.py')
            snapshot.verify_private_snapshot(root / PRIVATE_BEFORE, preflight.CONFIG_SIZES)
            saved = tuple((root / PRIVATE_BEFORE / f'block-{i}.bin').read_bytes()
                          for i in range(9))
            if saved != before_blocks:
                raise ValueError('Private configuration backup differs from the attached controller')
        with StockUSB(('GCU 1',)) as pad:
            topology = pad.device.bus, tuple(pad.device.port_numbers or ())
            if not topology[1]:
                raise ValueError("Use the original direct Mac USB port")
            print('Normal GCU verified; switching to its existing HOJA USB updater.', flush=True)
            pad.write(bytes((COMMAND, 0, 1)))
    device = wait_device(usb_backend(), topology)
    link = HojaLink(device)
    wrote = False
    try:
        original_boot_data = link.read(0, BOOT_SIZE)
        verify_installed_bootloader(original_boot_data)
        if EXPECTED_EMBEDDED_BOOT is not None:
            target = next(pair for pair in manifest['pairs'] if pair['name'] == TARGET_PAIR)
            reviewed_app = preflight.verified_closed_case_application(root, target,
                                                                       original_boot_data)
            if reviewed_app != app:
                raise ValueError('Reviewed diagnostic application differs from candidate')
        original_boot = digest(original_boot_data)
        top_data = link.read(TOP_OFFSET, FLASH_SIZE - TOP_OFFSET)
        original_top = digest(top_data)
        print('HOJA updater layout, bootloader, and private settings area read without writing.', flush=True)
        if args.action == 'resume':
            if original_boot != receipt['bootloader_sha256'] or \
                    original_top != receipt['private_top_sha256']:
                raise ValueError('Protected flash differs from the original installation receipt')
            wrote = True
            link.write_app(app)
        elif args.action == 'install':
            if input(f'Install RP2040 {TARGET_VERSION} through the closed-case updater? Type INSTALL: ').strip() != 'INSTALL':
                print('Canceled before flash write.')
            else:
                if link.read(TOP_OFFSET, FLASH_SIZE - TOP_OFFSET) != top_data:
                    raise ValueError('Private settings changed during the updater preflight')
                save_receipt(root, topology, original_boot_data, top_data)
                wrote = True
                link.write_app(app)
        if wrote:
            if digest(link.read(0, BOOT_SIZE)) != original_boot or \
                    digest(link.read(TOP_OFFSET, FLASH_SIZE - TOP_OFFSET)) != original_top:
                raise ValueError("Protected bootloader or private settings changed")
            print('Application readback matched. Bootloader and private settings unchanged.', flush=True)
        link.reboot()
    except BaseException:
        if wrote:
            print('Stopped in HOJA update mode. Do not disconnect during an active transfer; '
                  'the sealed-case updater can be used to resume the application write.', file=sys.stderr)
        elif args.action != 'resume':
            # A failed identity or integrity check must not strand an otherwise
            # healthy controller in update mode after a read-only probe.
            try:
                link.reboot()
            except BaseException:
                print('Could not confirm return to normal USB mode; reconnect the cable.',
                      file=sys.stderr)
        raise
    finally:
        link.close()
    time.sleep(1)
    after_version, after_radio, after_blocks = preflight.read_device_snapshot(
        root, manifest, TARGET_PAIR if wrote else SOURCE_PAIR)
    expected_blocks = expected_postinstall_blocks(before_blocks) if wrote else before_blocks
    if after_radio != 0xB005 or tuple(after_blocks) != expected_blocks:
        raise ValueError("Post-install radio version or configuration changed")
    if not wrote:
        print('Probe finished; original firmware and all nine blocks returned unchanged.')
    else:
        print(f'RP2040 {TARGET_VERSION} / ESP32 0xB005 and all nine configuration blocks verified.'
              ' Any documented volatile idle-policy marker was checked byte for byte.')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f'Closed-case update stopped: {error}')
