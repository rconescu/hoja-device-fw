"""Source-only RP2040 BOOTSEL adapter for private top-area recovery.

The public restore sequence supplies ordering and consent. This adapter has
no command-line entry point, and is not included in the owner recovery kit.
"""

import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile


FLASH_BASE = 0x10000000
TOP_OFFSET = 0xF0000
TOP_SIZE = 0x10000
SECTOR_SIZE = 4096
ROM_COMMAND_TIMEOUT_SECONDS = 90
UNMOUNT_TIMEOUT_SECONDS = 15


def _checked_tool(path, expected_sha256):
    path = Path(path)
    if path.is_symlink() or not path.is_file() or \
            len(expected_sha256) != 64 or \
            hashlib.sha256(path.read_bytes()).hexdigest() != expected_sha256:
        raise ValueError("Pinned ROM utility integrity failed")
    return path.resolve()


def _rom_devices(libusb):
    import usb.backend.libusb1
    import usb.core
    backend = usb.backend.libusb1.get_backend(find_library=lambda _: str(libusb))
    return list(usb.core.find(find_all=True, idVendor=0x2E8A, idProduct=0x0003,
                              backend=backend))


def _check_volume(volume):
    volume = Path(volume)
    return not volume.is_symlink() and volume.is_mount() and \
        "Board-ID: RPI-RP2" in (volume / "INFO_UF2.TXT").read_text()


def _unmount_volume(volume):
    try:
        result = subprocess.run(["/usr/sbin/diskutil", "unmount", str(volume)],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                timeout=UNMOUNT_TIMEOUT_SECONDS)
        return result.returncode == 0
    except subprocess.TimeoutExpired:
        return False


class PicotoolTopBackend:
    def __init__(self, picotool, picotool_sha256, libusb, libusb_sha256,
                 bus, ports, volume="/Volumes/RPI-RP2", *, runner=subprocess.run,
                 enumerate_rom=_rom_devices, volume_check=_check_volume,
                 unmount_volume=_unmount_volume, ask=input):
        self.picotool = _checked_tool(picotool, picotool_sha256)
        self.libusb = _checked_tool(libusb, libusb_sha256)
        self.picotool_sha256 = picotool_sha256
        self.libusb_sha256 = libusb_sha256
        self.bus = bus
        self.ports = tuple(ports)
        self.volume = volume
        self.runner = runner
        self.enumerate_rom = enumerate_rom
        self.volume_check = volume_check
        self.unmount_volume = unmount_volume
        self.ask = ask
        self.address = None
        self._write_authorized = False
        self._msc_unmounted = False
        self._allowed_sectors = set()
        self._trial_expected = ()
        self.expected_flash_id = None

    def verify_rom(self):
        self._write_authorized = False
        self._msc_unmounted = False
        self._allowed_sectors.clear()
        self._trial_expected = ()
        if not self.volume_check(self.volume):
            raise ValueError("RPI-RP2 ROM drive is absent or unexpected")
        devices = self.enumerate_rom(self.libusb)
        matches = [device for device in devices
                   if device.bus == self.bus and tuple(device.port_numbers or ()) == self.ports]
        if len(devices) != 1 or len(matches) != 1:
            raise ValueError("BOOTSEL ROM did not match the controller's original Mac port")
        self.address = matches[0].address

    def _run(self, *arguments):
        if self.address is None:
            raise ValueError("ROM device was not verified")
        try:
            _checked_tool(self.picotool, self.picotool_sha256)
            _checked_tool(self.libusb, self.libusb_sha256)
            mounted = self.volume_check(self.volume)
            if mounted == self._msc_unmounted:
                raise ValueError("RPI-RP2 ROM drive mount state changed during private recovery")
            if arguments[0] == "load" and not self._msc_unmounted:
                raise ValueError("BOOTSEL mass storage must be unmounted before flash writes")
            devices = self.enumerate_rom(self.libusb)
            if len(devices) != 1 or devices[0].bus != self.bus or \
                    tuple(devices[0].port_numbers or ()) != self.ports or \
                    devices[0].address != self.address:
                raise ValueError("BOOTSEL ROM USB identity changed during private recovery")
            result = self.runner([str(self.picotool), *arguments,
                                  "--bus", str(self.bus), "--address", str(self.address)],
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                 timeout=ROM_COMMAND_TIMEOUT_SECONDS)
            if result.returncode:
                # Keep device-specific IDs out of the diagnostic message. The
                # last tool lines usually identify a USB or RAM-helper failure.
                lines = [line.strip() for line in (getattr(result, "stdout", "") or "").splitlines()
                         if line.strip()]
                detail = " | ".join(lines[-3:])
                detail = re.sub(r"(?i)\b(?:0x)?[0-9a-f]{16}\b", "[redacted-id]", detail)
                detail = detail[:360]
                raise ValueError("Pinned picotool ROM operation failed"
                                 + (f" ({detail})" if detail else "")
                                 + "; keep BOOTSEL available")
            return getattr(result, "stdout", None)
        except BaseException:
            self._write_authorized = False
            self._allowed_sectors.clear()
            self._trial_expected = ()
            raise

    def read_flash_id(self):
        """Read the external flash UID through picotool's RAM-only helper.

        This is not a pure ROM READ command. It uploads and executes code in
        volatile SRAM, so callers must separately qualify its physical exit.
        No flash-write authorization may be active during this probe.
        """
        if self._write_authorized or self._msc_unmounted:
            raise ValueError("Flash ID probe must precede private flash-write consent")
        original_address = self.address
        output = self._run("info", "-d")
        matches = re.findall(r"(?im)^\s*flash id:\s*0x([0-9a-f]{16})\s*$", output or "")
        if len(matches) != 1 or matches[0].lower() in ("0" * 16, "f" * 16):
            raise ValueError("Pinned picotool returned no usable unique flash ID")
        self.verify_rom()
        if self.address != original_address:
            raise ValueError("BOOTSEL ROM USB identity changed after flash ID probe")
        return matches[0].lower()

    def require_flash_id(self, expected):
        if not isinstance(expected, str) or not re.fullmatch(r"[0-9a-f]{16}", expected) or \
                expected in ("0" * 16, "f" * 16):
            raise ValueError("Expected a usable flash ID from a private receipt")
        self.expected_flash_id = expected

    def _save(self, start, length):
        if start < FLASH_BASE + TOP_OFFSET or length not in (SECTOR_SIZE, TOP_SIZE) or \
                start + length > FLASH_BASE + TOP_OFFSET + TOP_SIZE or \
                (start - FLASH_BASE - TOP_OFFSET) % SECTOR_SIZE:
            raise ValueError("ROM read exceeds the private top-area bounds")
        with tempfile.TemporaryDirectory(prefix="gcu-rom-read-") as directory:
            output = Path(directory) / "read.bin"
            self._run("save", "-r", hex(start), hex(start + length),
                      "-v", str(output), "-t", "bin")
            data = output.read_bytes()
        if len(data) != length:
            self._write_authorized = False
            self._allowed_sectors.clear()
            self._trial_expected = ()
            raise ValueError("ROM read returned the wrong number of bytes")
        return data

    def read_top(self):
        return self._save(FLASH_BASE + TOP_OFFSET, TOP_SIZE)

    def read_sector(self, offset):
        return self._save(FLASH_BASE + offset, SECTOR_SIZE)

    def _confirm_write(self, changed, phrase, action="Restore"):
        self._write_authorized = False
        self._allowed_sectors.clear()
        self._trial_expected = ()
        if self.address is None or self._msc_unmounted:
            raise ValueError("A fresh mounted BOOTSEL ROM verification is required")
        if not changed or len(changed) > 16 or changed != sorted(set(changed)) or \
                any(not 0 <= index < 16 for index in changed):
            raise ValueError("Invalid private top-area sector plan")
        if self.expected_flash_id is not None and \
                self.read_flash_id() != self.expected_flash_id:
            raise ValueError("Private backup belongs to a different flash device")
        if self.ask(f"{action} {len(changed)} private top-flash sector(s)? Type {phrase}: ").strip() != phrase:
            raise ValueError("Owner did not authorize private top-flash restoration")
        if not self.unmount_volume(self.volume) or self.volume_check(self.volume):
            raise ValueError("Could not unmount the BOOTSEL mass-storage volume")
        devices = self.enumerate_rom(self.libusb)
        if len(devices) != 1 or devices[0].bus != self.bus or \
                tuple(devices[0].port_numbers or ()) != self.ports or \
                devices[0].address != self.address:
            raise ValueError("BOOTSEL ROM USB identity changed after volume unmount")
        self._msc_unmounted = True
        self._write_authorized = True
        self._allowed_sectors = set(changed)

    def confirm_top_write(self, changed):
        self._confirm_write(changed, "RESTORE GCU-R4K PRIVATE TOP")

    def cancel_write(self):
        self._write_authorized = False
        self._allowed_sectors.clear()
        self._trial_expected = ()

    def confirm_stale_trial_pair(self, index, trial_sector, original_sector):
        """Authorize exactly one tail-byte trial and its original-byte restore."""
        if type(index) is not int or not 0 <= index < 12 or \
                len(trial_sector) != SECTOR_SIZE or len(original_sector) != SECTOR_SIZE or \
                trial_sector[:-1] != original_sector[:-1] or \
                original_sector[-1] != 0xFF or trial_sector[-1] != 0xFE:
            raise ValueError("Invalid bounded stale-sector trial images")
        self._confirm_write([index], "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR",
                            action="Exercise and restore")
        self._trial_expected = (hashlib.sha256(trial_sector).digest(),
                                hashlib.sha256(original_sector).digest())

    def write_sector(self, offset, data):
        if not (TOP_OFFSET <= offset < TOP_OFFSET + TOP_SIZE) or \
                (offset - TOP_OFFSET) % SECTOR_SIZE or len(data) != SECTOR_SIZE:
            raise ValueError("ROM write exceeds one private top-area sector")
        index = (offset - TOP_OFFSET) // SECTOR_SIZE
        if not self._write_authorized or index not in self._allowed_sectors:
            raise ValueError("Owner did not authorize private top-flash restoration")
        if self._trial_expected:
            if hashlib.sha256(data).digest() != self._trial_expected[0]:
                self._write_authorized = False
                self._allowed_sectors.clear()
                self._trial_expected = ()
                raise ValueError("Trial sector write differs from the consented image")
            self._trial_expected = self._trial_expected[1:]
            if not self._trial_expected:
                self._allowed_sectors.remove(index)
        else:
            self._allowed_sectors.remove(index)  # No implicit retry after a partial write.
        try:
            with tempfile.TemporaryDirectory(prefix="gcu-rom-write-") as directory:
                image = Path(directory) / "sector.bin"
                image.write_bytes(data)
                os.chmod(image, 0o600)
                self._run("load", "-u", "-v", str(image), "-t", "bin",
                          "-o", hex(FLASH_BASE + offset))
        except BaseException:
            self._write_authorized = False
            self._allowed_sectors.clear()
            self._trial_expected = ()
            raise
