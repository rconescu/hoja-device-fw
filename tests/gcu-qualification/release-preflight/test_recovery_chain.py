"""Model a stopped two-processor install and independent source-pair recovery.

GCU_INSTALLER_TOOLS may point to an exact, checksummed owner package's tools.
The fake flash is intentionally not an RP2040/ESP32 target-binary emulator.
"""

import hashlib
import importlib.util
import os
from pathlib import Path
import sys
import unittest


TOOLS = Path(os.environ.get("GCU_INSTALLER_TOOLS",
    Path(__file__).resolve().parents[3] / "scripts"))


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, TOOLS / filename)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


PLAN = load("gcu_chain_plan", "gcu-release-plan.py")
SEQUENCE = load("gcu_chain_sequence", "gcu-update-sequence.py")
RESTORE = load("gcu_chain_restore", "gcu-top-restore-sequence.py")


def pair(name, rp, radio):
    return {"name": name, "rp2040": {"image": {"sha256": rp}},
            "esp32": {"segments": [{"image": {"sha256": item}}
                                  for item in radio]}}


MANIFEST = {"hardware": "GCU-R4K", "pairs": [
    pair("source", "a", ("b", "c", "d")),
    pair("target", "e", ("f", "g", "h"))]}
TOP_SOURCE = bytes([0xA5]) * RESTORE.TOP_SIZE


class SimulatedBoard:
    def __init__(self, stop):
        self.stop = stop
        self.rp = "source"
        self.radio = "source"
        self.top = bytearray(TOP_SOURCE)
        self.consent = []
        self.calls = []

    def read_pair(self, name):
        self.calls.append("read:" + name)
        if name == "target" and self.stop == "versions":
            raise ValueError("simulated target version mismatch")
        if self.rp != name or self.radio != name:
            raise ValueError("mixed or damaged firmware pair")
        return {"pair": name}

    def save_private_backup(self, source):
        self.calls.append("backup")
        return TOP_SOURCE

    def verify_both_rom_routes(self):
        self.calls.append("rom-checks")

    def require_source_unchanged(self, source, earlier):
        self.read_pair(source)

    def enter_and_probe_esp32_rom(self):
        self.calls.append("esp-rom")

    def enter_and_probe_rp2040_rom(self):
        self.calls.append("rp-rom")

    def confirm_processor_write(self, processor, target):
        self.consent.append(processor)

    def write_and_verify_esp32(self, target):
        self.radio = "damaged"
        if self.stop == "esp32-write":
            raise KeyboardInterrupt("simulated radio power loss")
        self.radio = target

    def write_and_verify_rp2040(self, target):
        self.rp = "damaged"
        self.top[0] ^= 1
        if self.stop == "rp2040-write":
            raise KeyboardInterrupt("simulated RP2040 power loss")
        self.rp = target

    def require_configuration_unchanged(self, backup, target):
        if bytes(self.top) != backup:
            raise ValueError("simulated configuration mismatch")

    def print_physical_acceptance_plan(self):
        pass

    # Application-independent ROM adapter model for the production restore sequence.
    def verify_rom(self):
        self.calls.append("independent-rp-rom")

    def read_top(self):
        return bytes(self.top)

    def confirm_top_write(self, changed):
        self.calls.append("new-top-consent")

    def write_sector(self, offset, data):
        at = offset - RESTORE.TOP_OFFSET
        self.top[at:at + RESTORE.SECTOR_SIZE] = data

    def read_sector(self, offset):
        at = offset - RESTORE.TOP_OFFSET
        return bytes(self.top[at:at + RESTORE.SECTOR_SIZE])


class RecoveryChainTests(unittest.TestCase):
    def test_interrupted_install_recovers_source_pair_and_private_top(self):
        plan = PLAN.transition_plan(MANIFEST, "source", "target")
        for stop in ("esp32-write", "rp2040-write", "versions"):
            with self.subTest(stop=stop):
                board = SimulatedBoard(stop)
                with self.assertRaises(SEQUENCE.TransitionFailure) as caught:
                    SEQUENCE.run_transition(plan, board)
                self.assertEqual(caught.exception.stage, stop if stop != "versions" else "versions")
                rollback = PLAN.interrupted_recovery_plan(MANIFEST, "source", "target", stop)
                if rollback["esp32_may_need_restore"]:
                    self.assertEqual(len(rollback["source_esp32_segments"]), 3)
                    board.radio = "source"  # Fake independent ESP32 ROM restore.
                if rollback["rp2040_may_need_restore"]:
                    self.assertIsNotNone(rollback["source_rp2040_image"])
                    board.rp = "source"  # Fake immutable RP2040 BOOTSEL restore.
                result = RESTORE.restore_top(TOP_SOURCE, hashlib.sha256(TOP_SOURCE).hexdigest(), board)
                self.assertIn(result["sectors_restored"], (0, 1))
                self.assertEqual(board.read_pair("source")["pair"], "source")
                self.assertEqual(bytes(board.top), TOP_SOURCE)
                self.assertFalse(rollback["automatic_rollback_available"])


if __name__ == "__main__":
    unittest.main()
