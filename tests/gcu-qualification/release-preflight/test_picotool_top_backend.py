"""Mock picotool and ROM topology around the source-only recovery adapter."""

import hashlib
import importlib.util
from pathlib import Path
import subprocess
from types import SimpleNamespace
import tempfile
import unittest
import zlib


SCRIPTS = Path(__file__).resolve().parents[3] / "scripts"


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / filename)
    module = importlib.util.module_from_spec(spec)
    import sys
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


BACKEND = load("gcu_picotool_backend", "gcu-picotool-top-backend.py")
SEQUENCE = load("gcu_restore_sequence", "gcu-top-restore-sequence.py")
TRIAL = load("gcu_private_sector_trial_backend", "gcu-private-sector-trial.py")


class PicotoolBackendTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.tool = self.root / "picotool"
        self.libusb = self.root / "libusb.dylib"
        self.tool.write_bytes(b"pinned picotool")
        self.libusb.write_bytes(b"pinned libusb")
        self.flash = bytearray([0xFF] * BACKEND.TOP_SIZE)
        self.flash[0] = 1
        self.flash[-1] = 2
        self.commands = []
        self.device = SimpleNamespace(bus=3, address=7, port_numbers=(2, 4))
        self.answer = "RESTORE GCU-R4K PRIVATE TOP"
        self.volume_present = True
        self.unmounts = 0

    def unmount(self, _):
        self.unmounts += 1
        self.volume_present = False
        return True

    def backend(self, **changes):
        args = dict(runner=self.run_picotool,
                    enumerate_rom=lambda _: [self.device],
                    volume_check=lambda _: self.volume_present,
                    unmount_volume=self.unmount, ask=lambda _: self.answer)
        args.update(changes)
        return BACKEND.PicotoolTopBackend(
            self.tool, hashlib.sha256(self.tool.read_bytes()).hexdigest(),
            self.libusb, hashlib.sha256(self.libusb.read_bytes()).hexdigest(),
            3, (2, 4), **args)

    def run_picotool(self, command, **kwargs):
        self.commands.append(command)
        self.assertEqual(kwargs["timeout"], BACKEND.ROM_COMMAND_TIMEOUT_SECONDS)
        self.assertEqual(command[-4:], ["--bus", "3", "--address", "7"])
        if command[1] == "save":
            start, end = int(command[3], 16), int(command[4], 16)
            self.assertGreaterEqual(start, BACKEND.FLASH_BASE + BACKEND.TOP_OFFSET)
            self.assertLessEqual(end, BACKEND.FLASH_BASE + BACKEND.TOP_OFFSET + BACKEND.TOP_SIZE)
            self.assertEqual(command[5], "-v")
            self.assertEqual(command[7:9], ["-t", "bin"])
            at = start - BACKEND.FLASH_BASE - BACKEND.TOP_OFFSET
            Path(command[6]).write_bytes(self.flash[at:at + end - start])
        elif command[1] == "load":
            offset = int(command[command.index("-o") + 1], 16)
            at = offset - BACKEND.FLASH_BASE - BACKEND.TOP_OFFSET
            payload = Path(command[4]).read_bytes()
            self.assertEqual(len(payload), BACKEND.SECTOR_SIZE)
            self.flash[at:at + len(payload)] = payload
        else:
            self.fail("Unexpected picotool operation")
        return SimpleNamespace(returncode=0)

    def test_bounded_recovery_with_exact_topology_and_final_readback(self):
        backend = self.backend()
        backup = bytes([0xFF] * BACKEND.TOP_SIZE)
        result = SEQUENCE.restore_top(backup, hashlib.sha256(backup).hexdigest(), backend)
        self.assertEqual(result["sectors_restored"], 2)
        self.assertEqual(self.flash, backup)
        writes = [command for command in self.commands if command[1] == "load"]
        self.assertEqual([command[command.index("-o") + 1] for command in writes],
                         ["0x100f0000", "0x100ff000"])
        self.assertTrue(all("-u" in command and "-v" in command for command in writes))
        self.assertEqual(self.unmounts, 1)

    def test_wrong_topology_or_denied_consent_never_loads(self):
        backup = bytes([0xFF] * BACKEND.TOP_SIZE)
        digest = hashlib.sha256(backup).hexdigest()
        for backend in (self.backend(enumerate_rom=lambda _: []),
                        self.backend(ask=lambda _: "NO")):
            self.commands = []
            with self.assertRaises(SEQUENCE.RestoreFailure):
                SEQUENCE.restore_top(backup, digest, backend)
            self.assertFalse(any(command[1] == "load" for command in self.commands))

    def test_tool_hash_and_sector_bounds_fail_closed(self):
        with self.assertRaisesRegex(ValueError, "integrity"):
            BACKEND.PicotoolTopBackend(self.tool, "0" * 64, self.libusb,
                                       hashlib.sha256(self.libusb.read_bytes()).hexdigest(),
                                       3, (2, 4))
        backend = self.backend()
        backend.verify_rom()
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET, bytes(BACKEND.SECTOR_SIZE))
        with self.assertRaisesRegex(ValueError, "exceeds"):
            backend.write_sector(BACKEND.TOP_OFFSET - BACKEND.SECTOR_SIZE,
                                 bytes(BACKEND.SECTOR_SIZE))
        backend.confirm_top_write([0])
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET + BACKEND.SECTOR_SIZE,
                                 bytes(BACKEND.SECTOR_SIZE))
        self.assertEqual(self.commands, [])

    def test_stale_trial_allows_only_two_exact_sector_images(self):
        original = bytes([0xFF]) * BACKEND.SECTOR_SIZE
        trial = original[:-1] + b"\xfe"
        backend = self.backend(ask=lambda _: "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR")
        backend.verify_rom()
        backend.confirm_stale_trial_pair(0, trial, original)
        backend.write_sector(BACKEND.TOP_OFFSET, trial)
        self.assertEqual(backend.read_sector(BACKEND.TOP_OFFSET), trial)
        backend.write_sector(BACKEND.TOP_OFFSET, original)
        self.assertEqual(backend.read_sector(BACKEND.TOP_OFFSET), original)
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET, original)
        self.assertEqual(len([command for command in self.commands if command[1] == "load"]), 2)

    def test_stale_trial_rejects_wrong_image_and_revokes_remaining_write(self):
        original = bytes([0xFF]) * BACKEND.SECTOR_SIZE
        trial = original[:-1] + b"\xfe"
        backend = self.backend(ask=lambda _: "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR")
        backend.verify_rom()
        with self.assertRaisesRegex(ValueError, "Invalid bounded"):
            backend.confirm_stale_trial_pair(12, trial, original)
        self.assertEqual(self.unmounts, 0)
        backend.confirm_stale_trial_pair(0, trial, original)
        with self.assertRaisesRegex(ValueError, "consented image"):
            backend.write_sector(BACKEND.TOP_OFFSET, original)
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET, trial)
        self.assertFalse(any(command[1] == "load" for command in self.commands))

    def test_complete_trial_uses_rom_backend_and_restores_exact_top(self):
        self.flash = bytearray([0xFF] * BACKEND.TOP_SIZE)
        for sector, record_id in enumerate([0] * 4 + [1] * 4 + [2, 3, 4, 6]):
            payload = bytes((record_id, sector))
            start = sector * BACKEND.SECTOR_SIZE
            self.flash[start:start + TRIAL.HEADER.size] = TRIAL.HEADER.pack(
                TRIAL.MAGIC, record_id, 0, sector + 1, len(payload), zlib.crc32(payload))
            self.flash[start + TRIAL.HEADER.size:start + TRIAL.HEADER.size + len(payload)] = payload
        backup = bytes(self.flash)
        backend = self.backend(ask=lambda _: "TRIAL AND RESTORE GCU-R4K PRIVATE SECTOR")
        result = TRIAL.exercise_stale_sector_trial(
            backup, hashlib.sha256(backup).hexdigest(), backend)
        self.assertEqual(result["sector_restored"], 0)
        self.assertEqual(self.flash, backup)
        writes = [command for command in self.commands if command[1] == "load"]
        self.assertEqual(len(writes), 2)
        self.assertEqual([command[command.index("-o") + 1] for command in writes],
                         ["0x100f0000"] * 2)
        self.assertEqual(self.unmounts, 1)

    def test_failed_write_revokes_rest_of_transaction(self):
        def failed_write(command, **kwargs):
            if command[1] == "load":
                self.commands.append(command)
                return SimpleNamespace(returncode=1)
            return self.run_picotool(command, **kwargs)

        backend = self.backend(runner=failed_write)
        backend.verify_rom()
        backend.confirm_top_write([0, 1])
        with self.assertRaisesRegex(ValueError, "operation failed"):
            backend.write_sector(BACKEND.TOP_OFFSET, bytes(BACKEND.SECTOR_SIZE))
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET + BACKEND.SECTOR_SIZE,
                                 bytes(BACKEND.SECTOR_SIZE))
        self.assertEqual(len([command for command in self.commands if command[1] == "load"]), 1)

    def test_failed_flash_id_probe_reports_tool_error_without_device_id(self):
        def failed_info(command, **kwargs):
            self.assertEqual(command[1:3], ["info", "-d"])
            return SimpleNamespace(returncode=1, stdout=(
                "Device Information\n flash id: 0x1020304050607080\n"
                "ERROR: RAM helper did not return to BOOTSEL\n"))

        backend = self.backend(runner=failed_info)
        backend.verify_rom()
        with self.assertRaisesRegex(ValueError, "RAM helper did not return") as caught:
            backend.read_flash_id()
        self.assertNotIn("1020304050607080", str(caught.exception))
        self.assertFalse(backend._write_authorized)

    def test_timed_out_write_revokes_remaining_sectors(self):
        def hung_write(command, **kwargs):
            if command[1] == "load":
                self.commands.append(command)
                raise subprocess.TimeoutExpired(command, kwargs["timeout"])
            return self.run_picotool(command, **kwargs)

        backend = self.backend(runner=hung_write)
        backup = bytes([0xFF] * BACKEND.TOP_SIZE)
        with self.assertRaises(SEQUENCE.RestoreFailure) as failure:
            SEQUENCE.restore_top(backup, hashlib.sha256(backup).hexdigest(), backend)
        self.assertEqual(failure.exception.stage, "sector-0")
        self.assertTrue(failure.exception.writes_started)
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET + 15 * BACKEND.SECTOR_SIZE,
                                 bytes([0xFF] * BACKEND.SECTOR_SIZE))
        self.assertEqual(len([command for command in self.commands if command[1] == "load"]), 1)

    def test_changed_rom_address_or_lost_volume_revokes_write(self):
        backend = self.backend()
        backend.verify_rom()
        backend.confirm_top_write([0])
        self.device.address = 8
        with self.assertRaisesRegex(ValueError, "identity changed"):
            backend.read_top()
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET, bytes(BACKEND.SECTOR_SIZE))
        self.device.address = 7
        self.volume_present = True  # Simulated remount before a new session.
        backend.verify_rom()
        backend.confirm_top_write([0])
        self.volume_present = True  # Unexpected remount after consent.
        with self.assertRaisesRegex(ValueError, "mount state changed"):
            backend.read_top()
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET, bytes(BACKEND.SECTOR_SIZE))
        self.assertEqual(self.commands, [])

    def test_utility_change_after_initial_verification_revokes_write(self):
        backend = self.backend()
        backend.verify_rom()
        backend.confirm_top_write([0])
        self.tool.write_bytes(b"changed utility")
        with self.assertRaisesRegex(ValueError, "integrity"):
            backend.write_sector(BACKEND.TOP_OFFSET, bytes(BACKEND.SECTOR_SIZE))
        self.assertEqual(self.commands, [])

    def test_interrupted_second_sector_requires_fresh_consent_and_resumes(self):
        backup = bytes([0xFF] * BACKEND.TOP_SIZE)
        digest = hashlib.sha256(backup).hexdigest()
        attempts = [0]

        def interrupted(command, **kwargs):
            if command[1] == "load":
                attempts[0] += 1
                if attempts[0] == 2:
                    self.commands.append(command)
                    offset = int(command[command.index("-o") + 1], 16)
                    at = offset - BACKEND.FLASH_BASE - BACKEND.TOP_OFFSET
                    self.flash[at:at + 256] = Path(command[4]).read_bytes()[:256]
                    return SimpleNamespace(returncode=1)
            return self.run_picotool(command, **kwargs)

        first = self.backend(runner=interrupted)
        with self.assertRaises(SEQUENCE.RestoreFailure) as failure:
            SEQUENCE.restore_top(backup, digest, first)
        self.assertTrue(failure.exception.writes_started)
        self.assertEqual(failure.exception.stage, "sector-15")
        self.assertEqual(attempts[0], 2)
        self.assertNotEqual(self.flash, backup)
        with self.assertRaisesRegex(ValueError, "authorize"):
            first.write_sector(BACKEND.TOP_OFFSET + 15 * BACKEND.SECTOR_SIZE,
                               bytes([0xFF] * BACKEND.SECTOR_SIZE))

        self.volume_present = True  # Fresh BOOTSEL mount for a new transaction.

        answers = []

        def fresh_consent(prompt):
            answers.append(prompt)
            return self.answer

        second = self.backend(ask=fresh_consent)
        result = SEQUENCE.restore_top(backup, digest, second)
        self.assertEqual(result["sectors_restored"], 1)
        self.assertEqual(len(answers), 1)
        self.assertEqual(self.flash, backup)

    def test_short_rom_read_revokes_pending_write(self):
        def short_read(command, **kwargs):
            if command[1] == "save":
                Path(command[6]).write_bytes(b"short")
                return SimpleNamespace(returncode=0)
            return self.run_picotool(command, **kwargs)

        backend = self.backend(runner=short_read)
        backend.verify_rom()
        backend.confirm_top_write([0])
        with self.assertRaisesRegex(ValueError, "wrong number"):
            backend.read_sector(BACKEND.TOP_OFFSET)
        with self.assertRaisesRegex(ValueError, "authorize"):
            backend.write_sector(BACKEND.TOP_OFFSET, bytes(BACKEND.SECTOR_SIZE))

    def test_unmount_failure_prevents_any_flash_write(self):
        backup = bytes([0xFF] * BACKEND.TOP_SIZE)
        backend = self.backend(unmount_volume=lambda _: False)
        with self.assertRaises(SEQUENCE.RestoreFailure) as failure:
            SEQUENCE.restore_top(backup, hashlib.sha256(backup).hexdigest(), backend)
        self.assertFalse(failure.exception.writes_started)
        self.assertFalse(any(command[1] == "load" for command in self.commands))
        self.assertTrue(self.volume_present)

    def test_noop_does_not_unmount_bootsel_volume(self):
        self.flash = bytearray([0xFF] * BACKEND.TOP_SIZE)
        backup = bytes(self.flash)
        result = SEQUENCE.restore_top(backup, hashlib.sha256(backup).hexdigest(),
                                      self.backend())
        self.assertEqual(result["sectors_restored"], 0)
        self.assertEqual(self.unmounts, 0)
        self.assertTrue(self.volume_present)

    def test_flash_id_probe_is_bound_to_verified_rom_and_does_not_load(self):
        uid = "10203040506070AB"

        def info(command, **kwargs):
            self.assertEqual(command[1:3], ["info", "-d"])
            self.assertEqual(command[-4:], ["--bus", "3", "--address", "7"])
            self.assertEqual(kwargs["timeout"], BACKEND.ROM_COMMAND_TIMEOUT_SECONDS)
            self.commands.append(command)
            return SimpleNamespace(returncode=0, stdout=f"Device Information\n flash id: 0x{uid}\n")

        backend = self.backend(runner=info)
        backend.verify_rom()
        self.assertEqual(backend.read_flash_id(), uid.lower())
        self.assertEqual(len(self.commands), 1)
        self.assertFalse(any(command[1] == "load" for command in self.commands))
        self.assertEqual(self.unmounts, 0)
        self.assertTrue(self.volume_present)

    def test_flash_id_probe_rejects_ambiguous_or_missing_id(self):
        for output in ("Device Information\n flash size: 1024K\n",
                       " flash id: 0x0000000000000000\n",
                       " flash id: 0xffffffffffffffff\n",
                       " flash id: 0x1020304050607080\n flash id: 0x1020304050607080\n",
                       " flash id: 0x1020304050607080 garbage\n"):
            backend = self.backend(runner=lambda *_, **__: SimpleNamespace(
                returncode=0, stdout=output))
            backend.verify_rom()
            with self.assertRaisesRegex(ValueError, "flash ID"):
                backend.read_flash_id()

    def test_flash_id_probe_rejects_changed_topology_and_write_phase(self):
        backend = self.backend(runner=lambda *_, **__: SimpleNamespace(
            returncode=0, stdout=" flash id: 0x1020304050607080\n"))
        backend.verify_rom()
        self.device.address = 8
        with self.assertRaisesRegex(ValueError, "identity changed"):
            backend.read_flash_id()
        self.device.address = 7
        backend.verify_rom()
        backend.confirm_top_write([0])
        with self.assertRaisesRegex(ValueError, "precede"):
            backend.read_flash_id()

    def test_flash_id_probe_rechecks_rom_after_ram_execution(self):
        def moved(command, **kwargs):
            self.device.address = 8
            return SimpleNamespace(returncode=0, stdout=" flash id: 0x1020304050607080\n")

        backend = self.backend(runner=moved)
        backend.verify_rom()
        with self.assertRaisesRegex(ValueError, "identity changed after"):
            backend.read_flash_id()
        self.assertEqual(self.unmounts, 0)

    def test_bound_restore_rechecks_flash_id_before_write_consent(self):
        expected_id = "1020304050607080"
        live_id = ["1020304050607081"]

        def run(command, **kwargs):
            if command[1] == "info":
                self.commands.append(command)
                return SimpleNamespace(returncode=0,
                    stdout=f"Device Information\n flash id: 0x{live_id[0]}\n")
            return self.run_picotool(command, **kwargs)

        backup = bytes([0xFF] * BACKEND.TOP_SIZE)
        digest = hashlib.sha256(backup).hexdigest()
        backend = self.backend(runner=run)
        backend.require_flash_id(expected_id)
        with self.assertRaises(SEQUENCE.RestoreFailure) as failure:
            SEQUENCE.restore_top(backup, digest, backend)
        self.assertEqual(failure.exception.stage, "consent")
        self.assertFalse(failure.exception.writes_started)
        self.assertFalse(any(command[1] == "load" for command in self.commands))
        self.assertEqual(self.unmounts, 0)

        live_id[0] = expected_id
        self.commands.clear()
        backend = self.backend(runner=run)
        backend.require_flash_id(expected_id)
        result = SEQUENCE.restore_top(backup, digest, backend)
        self.assertEqual(result["sectors_restored"], 2)
        self.assertEqual(sum(command[1] == "info" for command in self.commands), 1)
        self.assertEqual(self.unmounts, 1)


if __name__ == "__main__":
    unittest.main()
