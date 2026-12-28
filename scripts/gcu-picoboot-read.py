#!/usr/bin/env python3
"""Read the private RP2040 top flash area through immutable BOOTSEL PICOBOOT.

Only command 0x84 (READ) is sent. No flash erase, write, reboot, executable
upload or pairing operation exists in this tool. ROM access still requires
entering and later exiting BOOTSEL. The output can contain private keys.
"""

import argparse
import hashlib
import os
from pathlib import Path
import struct


FLASH_BASE = 0x10000000
TOP_OFFSET = 0xF0000
TOP_SIZE = 0x10000
SECTOR_SIZE = 4096
MAGIC = 0x431FD10B
READ = 0x84


def read_top(link) -> bytes:
    """Receive bounded PICOBOOT reads through an injected bulk link."""
    result = bytearray()
    for offset in range(TOP_OFFSET, TOP_OFFSET + TOP_SIZE, SECTOR_SIZE):
        address = FLASH_BASE + offset
        command = struct.pack("<IIBBHI", MAGIC, (offset - TOP_OFFSET) // SECTOR_SIZE + 1,
                              READ, 8, 0, SECTOR_SIZE)
        link.write(command + struct.pack("<II", address, SECTOR_SIZE) + bytes(8))
        block = bytearray()
        while len(block) < SECTOR_SIZE:
            chunk = link.read(SECTOR_SIZE - len(block))
            if not chunk:
                raise ValueError("PICOBOOT returned a short record-pool sector")
            block.extend(chunk)
        # Match Raspberry Pi picotool's OUT completion transfer after an IN read.
        link.write(b"\0")
        result.extend(block)
    return bytes(result)


class UsbBulkLink:
    def __init__(self, device):
        import usb.util
        self.device = device
        matches = []
        for interface in device.get_active_configuration():
            if interface.bInterfaceClass != 0xFF:
                continue
            endpoints = list(interface)
            incoming = [ep for ep in endpoints if usb.util.endpoint_direction(ep.bEndpointAddress) == usb.util.ENDPOINT_IN
                        and usb.util.endpoint_type(ep.bmAttributes) == usb.util.ENDPOINT_TYPE_BULK]
            outgoing = [ep for ep in endpoints if usb.util.endpoint_direction(ep.bEndpointAddress) == usb.util.ENDPOINT_OUT
                        and usb.util.endpoint_type(ep.bmAttributes) == usb.util.ENDPOINT_TYPE_BULK]
            if len(incoming) == len(outgoing) == 1:
                matches.append((interface, incoming[0], outgoing[0]))
        if len(matches) != 1:
            raise ValueError("Expected exactly one RP2040 PICOBOOT bulk interface")
        self.interface, self.incoming, self.outgoing = matches[0]
        usb.util.claim_interface(device, self.interface.bInterfaceNumber)

    def write(self, data: bytes) -> None:
        if self.device.write(self.outgoing.bEndpointAddress, data, timeout=5000) != len(data):
            raise ValueError("PICOBOOT did not accept the whole read command or acknowledgement")

    def read(self, length: int) -> bytes:
        return bytes(self.device.read(self.incoming.bEndpointAddress, length, timeout=5000))

    def close(self) -> None:
        import usb.util
        usb.util.release_interface(self.device, self.interface.bInterfaceNumber)
        usb.util.dispose_resources(self.device)


def save_private(output: Path, pool: bytes, checkout: Path | None) -> str:
    output = Path(output)
    resolved = output.resolve()
    if checkout is not None:
        checkout = checkout.resolve()
        allowed_local = checkout / "GCU-R4K-Local"
        if resolved.is_relative_to(checkout) and not resolved.is_relative_to(allowed_local):
            raise ValueError("Private pool dump must stay outside public source directories")
    if len(pool) != TOP_SIZE or output.is_symlink() or not output.parent.is_dir() or \
            output.parent.is_symlink():
        raise ValueError("Choose a new file in an existing private directory")
    checksum_file = output.with_name(output.name + ".sha256")
    descriptor = os.open(output, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    checksum_created = False
    try:
        with os.fdopen(descriptor, "wb") as file:
            if file.write(pool) != len(pool):
                raise OSError("Private top-area backup was not fully written")
            file.flush()
            os.fsync(file.fileno())
        digest = hashlib.sha256(pool).hexdigest()
        if hashlib.sha256(output.read_bytes()).hexdigest() != digest:
            raise OSError("Private top-area backup failed disk readback")
        checksum_fd = os.open(checksum_file, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        checksum_created = True
        with os.fdopen(checksum_fd, "w", encoding="ascii") as file:
            file.write(digest + "\n")
            file.flush()
            os.fsync(file.fileno())
        if checksum_file.read_text(encoding="ascii") != digest + "\n":
            raise OSError("Private top-area checksum failed disk readback")
        return digest
    except BaseException:
        output.unlink(missing_ok=True)
        if checksum_created:
            checksum_file.unlink(missing_ok=True)
        raise


def capture_verified_top(bus, ports, output, volume, libusb, libusb_sha256, checkout):
    """Double-read ROM, bind it to the known USB port, and save it privately."""
    if volume.is_symlink() or not volume.is_mount() or \
            "Board-ID: RPI-RP2" not in (volume / "INFO_UF2.TXT").read_text():
        raise ValueError("Expected mounted RP2040 BOOTSEL ROM at RPI-RP2")
    if not libusb.is_file() or libusb.is_symlink() or \
            len(libusb_sha256) != 64 or \
            hashlib.sha256(libusb.read_bytes()).hexdigest() != libusb_sha256:
        raise ValueError("Use the verified private recovery kit libusb")
    import usb.backend.libusb1
    import usb.core
    backend = usb.backend.libusb1.get_backend(find_library=lambda _: str(libusb.resolve()))
    devices = list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=0x0003,
                                 backend=backend))
    matches = [device for device in devices
               if device.bus == bus and tuple(device.port_numbers or ()) == tuple(ports)]
    if len(devices) != 1 or len(matches) != 1:
        raise ValueError("BOOTSEL ROM topology differs from the known GCU-R4K Mac port")
    link = UsbBulkLink(matches[0])
    try:
        first = read_top(link)
        second = read_top(link)
    finally:
        link.close()
    if first != second:
        raise ValueError("Record pool changed between read-only ROM passes")
    checksum = save_private(output, first, checkout)
    print(f"Saved 64 KiB private RP2040 top flash area; SHA-256 {checksum}. Exit BOOTSEL normally.")
    return checksum


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bus", type=int, required=True)
    parser.add_argument("--ports", type=int, nargs="+", required=True,
                        help="USB port path recorded from the same controller in normal mode")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--volume", type=Path, default=Path("/Volumes/RPI-RP2"))
    parser.add_argument("--libusb", type=Path, required=True,
                        help="Verified native libusb from the private recovery kit")
    parser.add_argument("--libusb-sha256", required=True,
                        help="Expected SHA-256 from the checked recovery-kit manifest")
    args = parser.parse_args()
    capture_verified_top(args.bus, args.ports, args.output, args.volume,
                         args.libusb, args.libusb_sha256,
                         Path(__file__).resolve().parent.parent)


if __name__ == "__main__":
    main()
