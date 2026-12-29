#!/usr/bin/env python3
"""Private, device-bound receipt for a closed-case RP2040 app-slot resume.

This module performs no USB or flash operations. A receipt is created only
after the owner consents to the original write and must be rechecked before
any resumed write. It is not proof that a nonbooting application is recoverable.
"""

import hashlib
import json
import os
from pathlib import Path
import stat


NAME = "pair-resume-receipt.json"
TOP_NAME = "rp2040-top-64k.bin"
FIELDS = frozenset(("schema", "source_pair", "target_pair", "usb_bus",
                    "usb_ports", "manifest_sha256", "app_sha256",
                    "bootloader_sha256", "private_top_sha256"))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def _private_directory(directory):
    directory = Path(directory)
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or \
            stat.S_IMODE(info.st_mode) & 0o077:
        raise ValueError("Resume directory must be an owner-only private directory")
    return directory


def _private_file(path, maximum):
    path = Path(path)
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or \
            stat.S_IMODE(info.st_mode) & 0o077 or info.st_size > maximum:
        raise ValueError("Resume file is missing, shared, or unexpectedly large")
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    try:
        if os.fstat(fd).st_ino != info.st_ino:
            raise ValueError("Resume file changed during opening")
        parts = []
        remaining = maximum + 1
        while remaining:
            part = os.read(fd, remaining)
            if not part:
                break
            parts.append(part)
            remaining -= len(part)
        data = b"".join(parts)
    finally:
        os.close(fd)
    if len(data) != info.st_size:
        raise ValueError("Resume file changed during reading")
    return data


def _expected(source_pair, target_pair, topology, manifest_bytes, app, boot, top):
    bus, ports = topology
    if not source_pair or not target_pair or source_pair == target_pair or \
            type(bus) is not int or bus < 0 or not ports or \
            any(type(port) is not int or port < 0 for port in ports) or \
            len(boot) != 0x8000 or len(top) != 0x10000 or not app or \
            len(app) > 0xEF000 - 0x8000:
        raise ValueError("Invalid closed-case resume identity or flash layout")
    return {"schema": 1, "source_pair": source_pair, "target_pair": target_pair,
            "usb_bus": bus, "usb_ports": list(ports),
            "manifest_sha256": digest(manifest_bytes), "app_sha256": digest(app),
            "bootloader_sha256": digest(boot), "private_top_sha256": digest(top)}


def create(directory, source_pair, target_pair, topology, manifest_bytes, app, boot, top):
    """Create a fresh receipt after consent and before the first app-sector write."""
    directory = _private_directory(directory)
    expected = _expected(source_pair, target_pair, topology, manifest_bytes, app, boot, top)
    if _private_file(directory / TOP_NAME, 0x10000) != top:
        raise ValueError("Private ROM backup differs from updater readback")
    path = directory / NAME
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
    fd = os.open(path, flags, 0o600)
    try:
        with os.fdopen(fd, "wb") as output:
            output.write((json.dumps(expected, sort_keys=True) + "\n").encode("ascii"))
            output.flush()
            os.fsync(output.fileno())
        folder_fd = os.open(directory, os.O_RDONLY)
        try:
            os.fsync(folder_fd)
        finally:
            os.close(folder_fd)
    except BaseException:
        path.unlink(missing_ok=True)
        raise
    verify(directory, source_pair, target_pair, topology, manifest_bytes, app, boot, top)
    return path


def verify(directory, source_pair, target_pair, topology, manifest_bytes, app, boot, top):
    """Bind the receipt to the exact private top, image, pair and USB port."""
    directory = _private_directory(directory)
    expected = _expected(source_pair, target_pair, topology, manifest_bytes, app, boot, top)
    if _private_file(directory / TOP_NAME, 0x10000) != top:
        raise ValueError("Private ROM backup differs from updater readback")
    raw = _private_file(directory / NAME, 2048)
    try:
        receipt = json.loads(raw)
    except (UnicodeError, json.JSONDecodeError) as error:
        raise ValueError("Invalid private resume receipt") from error
    if set(receipt) != FIELDS or receipt != expected:
        raise ValueError("Private resume receipt differs from reviewed package or device")
    return receipt


def topology_for(directory, source_pair, target_pair, manifest_bytes):
    """Read an untrusted same-port selector; full identity checks still follow USB reads."""
    directory = _private_directory(directory)
    raw = _private_file(directory / NAME, 2048)
    try:
        receipt = json.loads(raw)
    except (UnicodeError, json.JSONDecodeError) as error:
        raise ValueError("Invalid private resume receipt") from error
    if not isinstance(receipt, dict) or set(receipt) != FIELDS or \
            receipt.get("schema") != 1 or receipt.get("source_pair") != source_pair or \
            receipt.get("target_pair") != target_pair or \
            receipt.get("manifest_sha256") != digest(manifest_bytes):
        raise ValueError("Resume receipt is for another package or firmware pair")
    bus, ports = receipt["usb_bus"], receipt["usb_ports"]
    if type(bus) is not int or bus < 0 or type(ports) is not list or not ports or \
            any(type(port) is not int or port < 0 for port in ports) or \
            any(type(receipt[key]) is not str or len(receipt[key]) != 64 or
                any(char not in "0123456789abcdef" for char in receipt[key])
                for key in ("app_sha256", "bootloader_sha256", "private_top_sha256")):
        raise ValueError("Invalid same-port selector in resume receipt")
    return bus, tuple(ports)
