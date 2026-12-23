#!/usr/bin/env python3
"""Check or restore the three private calibration blocks of stock R4K firmware."""

import argparse
from pathlib import Path
import sys
import time

FIRMWARE = 1752900969
BLOCKS = {"analog": (2, 1024), "trigger": (4, 64), "imu": (5, 32)}
READ_CONFIG, WRITE_CONFIG, READ_STATIC, COMMAND = 1, 2, 3, 4
CHUNK_SIZE = 32
MAX_REPORTS = 192


def load_backup(directory):
    blocks = {}
    for name, (_, length) in BLOCKS.items():
        data = (directory / f"{name}.bin").read_bytes()
        if len(data) != length or data[0] != 0x11:
            raise ValueError(f"Invalid stock R4K {name} calibration block")
        blocks[name] = data
    return blocks


def receive(usb, report, block, predicate):
    from usb.core import USBTimeoutError

    end = time.monotonic() + 4
    for _ in range(MAX_REPORTS):
        if time.monotonic() >= end:
            break
        try:
            packet = usb.read()
        except USBTimeoutError:
            # Reading stock wireless metadata starts the baseband and can
            # legitimately outlast one bulk transfer's timeout.
            continue
        if len(packet) >= 4 and packet[:2] == bytes((report, block)) and predicate(packet):
            return packet
    raise ValueError(f"Controller did not finish WebUSB block {block}")


def read_block(usb, report, block, length=None):
    result = bytearray()
    short_chunk = False

    def collect(packet):
        nonlocal short_chunk
        size, index = packet[2:4]
        if index == 0xFF:
            if size or not result or (length is not None and len(result) != length):
                raise ValueError(f"Unexpected length for WebUSB block {block}")
            return True
        if (short_chunk or index * CHUNK_SIZE != len(result) or not 1 <= size <= CHUNK_SIZE
                or (length is not None and size != min(CHUNK_SIZE, length - len(result)))):
            raise ValueError(f"Unexpected chunk for WebUSB block {block}")
        if len(packet) < 4 + size:
            raise ValueError(f"Truncated WebUSB block {block}")
        result.extend(packet[4:4 + size])
        short_chunk = size < CHUNK_SIZE
        return False

    usb.write(bytes((report, block)))
    receive(usb, report, block, collect)
    return bytes(result)


def check_firmware(usb):
    data = read_block(usb, READ_STATIC, 0, 802)
    if data[:16].split(b"\0", 1)[0] != b"GCU-R4K" or int.from_bytes(data[704:708], "little") != FIRMWARE:
        raise ValueError(f"Restore the vendor GCU-R4K firmware {FIRMWARE} first")


def restore(usb, values, apply=False):
    check_firmware(usb)
    current = {name: read_block(usb, READ_CONFIG, index, size)
               for name, (index, size) in BLOCKS.items()}
    if any(data[0] != 0x11 for data in current.values()):
        raise ValueError("Unexpected calibration format on target")

    differences = [name for name in BLOCKS if current[name] != values[name]]
    if not apply or not differences:
        return differences

    for name in differences:
        index, size = BLOCKS[name]
        data = values[name]
        for offset in range(0, size, CHUNK_SIZE):
            chunk = data[offset:offset + CHUNK_SIZE]
            usb.write(bytes((WRITE_CONFIG, index, len(chunk), offset // CHUNK_SIZE)) + chunk)
        usb.write(bytes((WRITE_CONFIG, index, 0, 0xFF)))

    # Verify the complete live blocks before issuing the single nonvolatile save.
    for name, (index, size) in BLOCKS.items():
        if read_block(usb, READ_CONFIG, index, size) != values[name]:
            raise ValueError("Readback failed before save. Reconnect the stock controller before retrying.")
    usb.write(bytes((COMMAND, 0, 0xFF)))
    ack = receive(usb, COMMAND, 0, lambda packet: packet[2] == 0xFF)
    if ack[3] != 1:
        raise ValueError("Controller did not acknowledge Save All. Check again after reconnecting.")
    return differences


class StockUSB:
    def __init__(self, names=("GCU-R4K",)):
        self.names = names

    def __enter__(self):
        import usb.backend.libusb1
        import usb.core
        import usb.util

        lib = Path(__file__).resolve().parent / "libusb-1.0.0.dylib"
        backend = usb.backend.libusb1.get_backend(find_library=lambda _: str(lib)) if lib.exists() else None
        matches = []
        for vendor, product in ((0x057E, 0x2009), (0x2E8A, 0x10DD), (0x2E8A, 0x10C6)):
            for device in usb.core.find(find_all=True, idVendor=vendor, idProduct=product, backend=backend):
                if device.product in self.names and device.manufacturer == "HHL":
                    matches.append(device)
        if len(matches) != 1:
            raise ValueError("Connect exactly one matching GCU-R4K by USB in Switch mode and close HHL Gamepad Config")
        self.device = matches[0]
        self.usb_util = usb.util
        interfaces = [entry for entry in self.device.get_active_configuration()
                      if entry.bInterfaceClass == 0xFF and entry.bInterfaceSubClass == 0
                      and {endpoint.bEndpointAddress for endpoint in entry
                           if endpoint.bmAttributes & 3 == 2} == {0x02, 0x82}]
        if len(interfaces) != 1:
            raise ValueError("Unexpected GCU-R4K WebUSB interface")
        self.interface = interfaces[0].bInterfaceNumber
        usb.util.claim_interface(self.device, self.interface)
        return self

    def __exit__(self, *_):
        self.usb_util.dispose_resources(self.device)

    def read(self, timeout=750):
        return bytes(self.device.read(0x82, 64, timeout=timeout))

    def write(self, data):
        if self.device.write(0x02, data, timeout=750) != len(data):
            raise ValueError("Incomplete WebUSB write")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("check", "compare", "restore"))
    parser.add_argument("private_backup", type=Path)
    args = parser.parse_args()
    values = load_backup(args.private_backup)
    if args.action == "check":
        print("All three local calibration blocks match the stock firmware's format.")
        return
    with StockUSB() as usb:
        differences = restore(usb, values, apply=args.action == "restore")
    if not differences:
        print("Device calibration matches the private backup.")
    elif args.action == "compare":
        print("Different blocks:", ", ".join(differences))
    else:
        print("Restored and saved:", ", ".join(differences))
        print("Reconnect and run compare to confirm persistence.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as error:
        sys.exit(str(error))
