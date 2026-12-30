"""Synthetic record-pool checks for the private, read-only bond inspector."""

import binascii
import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location("bond_reader", ROOT / "scripts/read-gcu-native-bond.py")
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)

own = bytes.fromhex("020000000002")
host = bytes.fromhex("020000000001")
key = bytes(range(16))  # Synthetic only; no device pairing material.


def sector(seq, device=own, corrupt=False):
    payload = reader.PAIRING.pack(0x4B50324E, 1, 0xFFFF, device, host, key)
    whole = bytearray([0xFF]) * reader.SECTOR
    reader.HEADER.pack_into(whole, 0, 0x43455248, 6, 0xFFFF, seq,
                            len(payload), binascii.crc32(payload))
    whole[reader.HEADER.size:reader.HEADER.size + len(payload)] = payload
    if corrupt:
        whole[reader.HEADER.size + 1] ^= 1
    return whole


blank = bytes([0xFF]) * (reader.POOL_END - reader.POOL_BEGIN)
assert reader.bond_status(blank, own) == (False, 0)
pool = bytearray(blank)
pool[:reader.SECTOR] = sector(10)
assert reader.bond_status(pool, own) == (True, 10)
assert reader.bond_matches_reference(pool, own, own + host + key)
assert reader.bond_reference_components(pool, own, own + host + key) == (True, True)
assert not reader.bond_matches_reference(pool, own, own + bytes(6) + key)
assert reader.bond_reference_components(pool, own, own + bytes(6) + key) == (False, True)
pool[reader.SECTOR:2 * reader.SECTOR] = sector(11, corrupt=True)
assert reader.bond_status(pool, own) == (True, 10)
assert reader.bond_matches_reference(pool, own, own + host + key)
pool[2 * reader.SECTOR:3 * reader.SECTOR] = sector(12, device=host)
assert reader.bond_status(pool, own) == (False, 12)
assert not reader.bond_matches_reference(pool, own, own + host + key)
print("PASS native bond record parser")
