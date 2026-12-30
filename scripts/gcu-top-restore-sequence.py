"""Application-independent top-flash restore state machine; no USB adapter here.

The backend must identify one GCU-R4K ROM on the expected Mac port, ask the
owner for exact write consent, and implement bounded sector write/read calls.
Failures never retry or reboot automatically.
"""

from dataclasses import dataclass
import hashlib


TOP_SIZE = 0x10000
SECTOR_SIZE = 4096
TOP_OFFSET = 0xF0000


@dataclass(frozen=True)
class RestoreFailure(Exception):
    stage: str
    writes_started: bool
    cause: str

    def __str__(self):
        action = ("Keep the controller in BOOTSEL and use the private backup; "
                  "a top-flash write may be incomplete." if self.writes_started else
                  "No top-flash write was requested; exit BOOTSEL normally.")
        return f"{self.stage}: {self.cause}. {action}"


def restore_top(backup: bytes, expected_sha256: str, backend) -> dict:
    """One bounded owner-authorized pass; backend owns all physical operations."""
    stage = "backup"
    writes_started = False
    try:
        if len(backup) != TOP_SIZE or hashlib.sha256(backup).hexdigest() != expected_sha256:
            raise ValueError("Private top-area backup failed size or SHA-256 verification")
        stage = "rom"
        backend.verify_rom()
        stage = "current"
        first = backend.read_top()
        second = backend.read_top()
        if len(first) != TOP_SIZE or second != first:
            raise ValueError("Two live ROM top-area reads disagree")
        changed = [index for index in range(TOP_SIZE // SECTOR_SIZE)
                   if first[index * SECTOR_SIZE:(index + 1) * SECTOR_SIZE] !=
                   backup[index * SECTOR_SIZE:(index + 1) * SECTOR_SIZE]]
        if not changed:
            return {"sectors_restored": 0, "verified_sha256": expected_sha256}
        stage = "consent"
        backend.confirm_top_write(changed)
        # Consent can take minutes. Do not apply a plan based on stale flash:
        # another utility or a USB reset may have changed private records.
        stage = "post-consent"
        if backend.read_top() != first or backend.read_top() != first:
            raise ValueError("Private top area changed after consent; make a new plan")
        for index in changed:
            offset = TOP_OFFSET + index * SECTOR_SIZE
            expected = backup[index * SECTOR_SIZE:(index + 1) * SECTOR_SIZE]
            stage = f"sector-{index}"
            # Check the sector immediately before its erase/write as well.
            if backend.read_sector(offset) != first[index * SECTOR_SIZE:(index + 1) * SECTOR_SIZE]:
                raise ValueError("Private sector changed since the restore plan")
            writes_started = True
            backend.write_sector(offset, expected)
            if backend.read_sector(offset) != expected:
                raise ValueError("Sector readback differs from the private backup")
        stage = "final"
        first = backend.read_top()
        second = backend.read_top()
        if len(first) != TOP_SIZE or first != second or \
                hashlib.sha256(first).hexdigest() != expected_sha256:
            raise ValueError("Final top-area ROM readback failed")
        return {"sectors_restored": len(changed), "verified_sha256": expected_sha256}
    except (Exception, KeyboardInterrupt) as error:
        cancel = getattr(backend, "cancel_write", None)
        if stage != "backup" and callable(cancel):
            cancel()
        raise RestoreFailure(stage, writes_started, str(error)) from error
