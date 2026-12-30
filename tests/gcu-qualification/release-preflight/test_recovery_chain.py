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
        self.writes = []

    def read_pair(self, name):
        self.calls.append("read:" + name)
        if name == "source" and self.stop == "identify":
            raise ValueError("simulated source identity mismatch")
        if name == "target" and self.stop == "versions":
            raise ValueError("simulated target version mismatch")
        if self.rp != name or self.radio != name:
            raise ValueError("mixed or damaged firmware pair")
        return {"pair": name}

    def save_private_backup(self, source):
        self.calls.append("backup")
        if self.stop == "backup":
            raise ValueError("simulated private backup failure")
        return TOP_SOURCE

    def verify_both_rom_routes(self):
        self.calls.append("rom-checks")
        if self.stop == "recovery":
            raise ValueError("simulated independent ROM preflight failure")

    def require_source_unchanged(self, source, earlier):
        self.read_pair(source)

    def enter_and_probe_esp32_rom(self):
        self.calls.append("esp-rom")
        if self.stop == "esp32-rom":
            raise ValueError("simulated ESP32 ROM probe failure")

    def enter_and_probe_rp2040_rom(self):
        self.calls.append("rp-rom")
        if self.stop == "rp2040-rom":
            raise ValueError("simulated RP2040 ROM probe failure")

    def confirm_processor_write(self, processor, target):
        self.consent.append(processor)
        if self.stop == processor + "-consent":
            raise ValueError("simulated owner refusal")

    def write_and_verify_esp32(self, target):
        self.writes.append("esp32")
        self.radio = "damaged"
        if self.stop == "esp32-write":
            raise KeyboardInterrupt("simulated radio power loss")
        self.radio = target

    def write_and_verify_rp2040(self, target):
        self.writes.append("rp2040")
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
    def test_every_prewrite_failure_stops_without_a_flash_request(self):
        plan = PLAN.transition_plan(MANIFEST, "source", "target")
        for stage in ("identify", "backup", "recovery", "esp32-rom", "esp32-consent"):
            with self.subTest(stage=stage):
                board = SimulatedBoard(stage)
                with self.assertRaises(SEQUENCE.TransitionFailure) as caught:
                    SEQUENCE.run_transition(plan, board)
                self.assertEqual(caught.exception.stage, stage)
                self.assertEqual(board.writes, [])
                self.assertEqual(board.rp, "source")
                self.assertEqual(board.radio, "source")
                self.assertEqual(bytes(board.top), TOP_SOURCE)
                self.assertNotIn("rp2040", board.consent)

    def test_radio_success_then_rp2040_prewrite_failure_requires_mixed_pair_recovery(self):
        plan = PLAN.transition_plan(MANIFEST, "source", "target")
        for stage in ("rp2040-rom", "rp2040-consent"):
            with self.subTest(stage=stage):
                board = SimulatedBoard(stage)
                with self.assertRaises(SEQUENCE.TransitionFailure) as caught:
                    SEQUENCE.run_transition(plan, board)
                self.assertEqual(caught.exception.stage, stage)
                self.assertEqual(board.writes, ["esp32"])
                self.assertEqual(board.rp, "source")
                self.assertEqual(board.radio, "target")
                self.assertIn("restore the source radio image", caught.exception.recovery)
                self.assertFalse(PLAN.interrupted_recovery_plan(
                    MANIFEST, "source", "target", stage)["automatic_rollback_available"])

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

    def test_private_restore_rejects_changed_flash_after_consent(self):
        class ChangedAfterConsent(SimulatedBoard):
            def confirm_top_write(self, changed):
                super().confirm_top_write(changed)
                self.top[1] ^= 1

        board = ChangedAfterConsent(None)
        board.top[0] ^= 1
        with self.assertRaises(RESTORE.RestoreFailure) as caught:
            RESTORE.restore_top(TOP_SOURCE, hashlib.sha256(TOP_SOURCE).hexdigest(), board)
        self.assertEqual(caught.exception.stage, "post-consent")
        self.assertFalse(caught.exception.writes_started)
        self.assertEqual(board.calls.count("new-top-consent"), 1)
        self.assertEqual(board.read_pair("source")["pair"], "source")
        self.assertNotEqual(bytes(board.top), TOP_SOURCE)

    def test_private_restore_stops_on_first_failed_sector_readback(self):
        class InterruptedSector(SimulatedBoard):
            def __init__(self):
                super().__init__(None)
                self.sector_writes = []

            def write_sector(self, offset, data):
                self.sector_writes.append(offset)
                self.top[offset - RESTORE.TOP_OFFSET] = data[0]

        board = InterruptedSector()
        board.top[0] ^= 1
        board.top[1] ^= 1
        board.top[RESTORE.SECTOR_SIZE] ^= 1
        with self.assertRaises(RESTORE.RestoreFailure) as caught:
            RESTORE.restore_top(TOP_SOURCE, hashlib.sha256(TOP_SOURCE).hexdigest(), board)
        self.assertEqual(caught.exception.stage, "sector-0")
        self.assertTrue(caught.exception.writes_started)
        self.assertEqual(board.sector_writes, [RESTORE.TOP_OFFSET])
        self.assertNotEqual(bytes(board.top), TOP_SOURCE)


if __name__ == "__main__":
    unittest.main()
