"""Extract a GCU-R4K application from a verified RP2040 UF2 image.

The closed-case HOJA updater writes only the application slot. Refuse an image
that would require replacing the preserved bootloader or private flash area.
This module performs no USB or flash operations.
"""

import hashlib
import re
import struct


FLASH_BASE = 0x10000000
BOOT_SIZE = 0x8000
STAGE_OFFSET = 0xEF000
UF2_BLOCK_SIZE = 512
UF2_PAYLOAD_SIZE = 256
UF2_FAMILY_RP2040 = 0xE48BFF56
UF2_START = (0x0A324655, 0x9E5D5157)
UF2_END = 0x0AB16F30


def application_from_uf2(image: bytes, installed_bootloader: bytes, *,
                         exact_binary: bytes,
                         reviewed_target_bootloader_sha256: str | None = None) -> bytes:
    """Return exact BIN app bytes, rejecting an unreviewed UF2 bootloader change.

    A different embedded bootloader need not prevent an app-only update: the
    physically qualified 0005 image is an example. Such a transition needs a
    separately reviewed, pinned target-bootloader digest. Matching the digest
    does not itself prove application ABI compatibility.
    """
    if len(installed_bootloader) != BOOT_SIZE or not image or \
            len(image) % UF2_BLOCK_SIZE:
        raise ValueError("Incomplete RP2040 UF2 or bootloader")
    total = len(image) // UF2_BLOCK_SIZE
    raw = bytearray()
    for number in range(total):
        block = image[number * UF2_BLOCK_SIZE:(number + 1) * UF2_BLOCK_SIZE]
        start0, start1, flags, address, size, index, count, family = \
            struct.unpack_from("<8I", block)
        if (start0, start1) != UF2_START or \
                struct.unpack_from("<I", block, 508)[0] != UF2_END or \
                flags != 0x2000 or size != UF2_PAYLOAD_SIZE or \
                index != number or count != total or family != UF2_FAMILY_RP2040 or \
                address != FLASH_BASE + number * UF2_PAYLOAD_SIZE or \
                address + size > FLASH_BASE + STAGE_OFFSET:
            raise ValueError("UF2 layout is not a contiguous GCU-R4K application image")
        raw.extend(block[32:32 + UF2_PAYLOAD_SIZE])
    if len(raw) <= BOOT_SIZE:
        raise ValueError("UF2 contains no RP2040 application")
    if not isinstance(exact_binary, bytes) or \
            not BOOT_SIZE < len(exact_binary) <= len(raw) or \
            bytes(raw[:len(exact_binary)]) != exact_binary or \
            any(raw[len(exact_binary):]):
        raise ValueError("Exact BIN differs from the UF2 or has invalid padding")
    embedded_boot = bytes(raw[:BOOT_SIZE])
    if reviewed_target_bootloader_sha256 is not None and (
            not isinstance(reviewed_target_bootloader_sha256, str) or
            not re.fullmatch(r"[0-9a-f]{64}", reviewed_target_bootloader_sha256) or
            hashlib.sha256(embedded_boot).hexdigest() != reviewed_target_bootloader_sha256):
        raise ValueError("UF2 bootloader differs from the reviewed target hash")
    if embedded_boot != installed_bootloader and reviewed_target_bootloader_sha256 is None:
        raise ValueError("UF2 bootloader differs without a reviewed compatibility hash")
    return exact_binary[BOOT_SIZE:]
