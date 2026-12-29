"""Plan and orchestrate a bounded, one-sector private-flash restore trial.

No USB adapter or CLI is included. A caller must supply a checked, owner-gated
ROM backend. Keep the returned sector private: it contains real configuration
or pairing payload from the owner capture.
"""

from dataclasses import dataclass, field
import hashlib
import struct
import zlib


TOP_SIZE = 0x10000
POOL_SECTORS = 12
SECTOR_SIZE = 4096
RECORD_IDS = 11
HEADER = struct.Struct("<IHHIII")
MAGIC = 0x43455248


@dataclass(frozen=True)
class SectorTrialPlan:
    sector: int
    tail_offset: int
    surviving_older_copies: int
    trial_sector: bytes = field(repr=False)


@dataclass(frozen=True)
class SectorTrialFailure(Exception):
    stage: str
    writes_started: bool
    cause: str

    def __str__(self):
        action = ("Leave BOOTSEL available; the trial sector may need restoration."
                  if self.writes_started else "No flash write was requested.")
        return f"{self.stage}: {self.cause}. {action}"


def preflight_stale_trial(backup: bytes, expected_sha256: str,
                          first_live_read: bytes, second_live_read: bytes) -> SectorTrialPlan:
    """Fail closed unless a fresh, double-read ROM image matches the backup exactly."""
    if len(backup) != TOP_SIZE or hashlib.sha256(backup).hexdigest() != expected_sha256:
        raise ValueError("Private top backup failed size or SHA-256 verification")
    if len(first_live_read) != TOP_SIZE or second_live_read != first_live_read:
        raise ValueError("Two live top-area reads disagree")
    if first_live_read != backup:
        raise ValueError("Live top area differs from the private backup")
    return plan_stale_sector_trial(backup)


def plan_stale_sector_trial(top: bytes) -> SectorTrialPlan:
    """Choose one older valid record while preserving the current and two fallbacks.

    The trial changes only the last, unused 0xFF byte to 0xFE. This retains
    the record header, payload and CRC even if the modified write completes.
    An interrupted sector erase can still destroy that older copy, so a
    physical trial needs separate consent and a verified restoration route.
    """
    if len(top) != TOP_SIZE:
        raise ValueError("Expected the complete 64 KiB private top capture")

    records = []
    for sector in range(POOL_SECTORS):
        part = top[sector * SECTOR_SIZE:(sector + 1) * SECTOR_SIZE]
        magic, record_id, _, sequence, length, crc = HEADER.unpack_from(part)
        if magic != MAGIC or record_id >= RECORD_IDS or length > SECTOR_SIZE - HEADER.size:
            raise ValueError("Record pool contains an unknown or incomplete sector")
        if zlib.crc32(part[HEADER.size:HEADER.size + length]) != crc:
            raise ValueError("Record pool contains a CRC-invalid sector")
        records.append((sector, record_id, sequence, length))

    if len({sequence for _, _, sequence, _ in records}) != POOL_SECTORS:
        raise ValueError("Record sequence numbers are not unique")
    newest = {}
    copies = {}
    for sector, record_id, sequence, _ in records:
        copies[record_id] = copies.get(record_id, 0) + 1
        if record_id not in newest or sequence > newest[record_id][1]:
            newest[record_id] = (sector, sequence)

    candidates = sorted((sequence, sector, record_id, length)
                        for sector, record_id, sequence, length in records
                        if copies[record_id] >= 4 and newest[record_id][0] != sector and
                        HEADER.size + length < SECTOR_SIZE and
                        top[(sector + 1) * SECTOR_SIZE - 1] == 0xFF)
    if not candidates:
        raise ValueError("No stale sector has two other valid fallback copies and an unused tail")

    _, sector, record_id, _ = candidates[0]
    trial = bytearray(top[sector * SECTOR_SIZE:(sector + 1) * SECTOR_SIZE])
    trial[-1] = 0xFE
    return SectorTrialPlan(sector=sector, tail_offset=SECTOR_SIZE - 1,
                           surviving_older_copies=copies[record_id] - 2,
                           trial_sector=bytes(trial))


def exercise_stale_sector_trial(backup: bytes, expected_sha256: str, backend) -> dict:
    """Use one exact-byte mutation and restoration under the backend's owner gate.

    A failure after either write is never retried or rebooted here. The caller
    must preserve BOOTSEL and the private backup for a separately reviewed
    recovery pass.
    """
    stage = "backup"
    writes_started = False
    try:
        if len(backup) != TOP_SIZE or hashlib.sha256(backup).hexdigest() != expected_sha256:
            raise ValueError("Private top backup failed size or SHA-256 verification")
        stage = "rom"
        backend.verify_rom()
        stage = "current"
        first = backend.read_top()
        second = backend.read_top()
        plan = preflight_stale_trial(backup, expected_sha256, first, second)
        start = plan.sector * SECTOR_SIZE
        original = backup[start:start + SECTOR_SIZE]
        trial_top = backup[:start] + plan.trial_sector + backup[start + SECTOR_SIZE:]
        stage = "consent"
        backend.confirm_stale_trial_pair(plan.sector, plan.trial_sector, original)
        stage = "last-prewrite-read"
        if backend.read_top() != backup or backend.read_top() != backup:
            backend.cancel_write()
            raise ValueError("Private top area changed after flash-ID and write consent")
        offset = 0xF0000 + start
        stage = "trial-write"
        writes_started = True
        backend.write_sector(offset, plan.trial_sector)
        if backend.read_sector(offset) != plan.trial_sector:
            raise ValueError("Trial sector readback differs")
        stage = "trial-readback"
        if backend.read_top() != trial_top or backend.read_top() != trial_top:
            raise ValueError("Trial top-area double readback differs")
        stage = "restore-write"
        backend.write_sector(offset, original)
        if backend.read_sector(offset) != original:
            raise ValueError("Restored sector readback differs")
        stage = "final"
        if backend.read_top() != backup or backend.read_top() != backup:
            raise ValueError("Final top-area double readback differs")
        return {"sector_restored": plan.sector, "verified_sha256": expected_sha256}
    except (Exception, KeyboardInterrupt) as error:
        raise SectorTrialFailure(stage, writes_started, str(error)) from error
