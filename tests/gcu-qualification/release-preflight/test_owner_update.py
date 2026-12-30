"""The owner launcher must plan before it can request a physical update."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
HELPER = ROOT / "scripts/gcu-owner-update.py"


class OwnerUpdateTests(unittest.TestCase):
    def make_package(self, directory, fail_plan=False):
        package = directory / "package"
        package.mkdir()
        (package / "compatibility.json").write_text(json.dumps({
            "hardware": "GCU-R4K", "pairs": [
                {"name": "installed"}, {"name": "enhanced"},
            ],
        }))
        script = package / "Installer.command"
        script.write_text("#!/bin/zsh\n"
                          "print -r -- \"$*\" >> \"${GCU_FAKE_UPDATE_LOG}\"\n"
                          + ("if [[ \"$*\" != *--execute* ]]; then exit 3; fi\n"
                             if fail_plan else "") + "exit 0\n")
        script.chmod(0o755)
        return package

    def run_helper(self, package, commands, log):
        return subprocess.run([sys.executable, str(HELPER), "--package", str(package)],
                              input=commands, text=True, capture_output=True,
                              env=dict(os.environ, GCU_FAKE_UPDATE_LOG=str(log)),
                              check=False)

    def test_cancel_after_plan_never_requests_execute(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            package = self.make_package(directory)
            log = directory / "calls"
            result = self.run_helper(package, "1\n2\n\n", log)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("No controller operation requested", result.stdout)
            self.assertEqual(log.read_text().splitlines(), [
                "--from-pair installed --to-pair enhanced"])

    def test_same_pair_requires_separate_reinstall_word_and_stays_plan_only(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            package = self.make_package(directory)
            log = directory / "calls"
            canceled = self.run_helper(package, "1\n1\n\n", log)
            self.assertNotEqual(canceled.returncode, 0)
            self.assertFalse(log.exists())
            planned = self.run_helper(package, "1\n1\nREINSTALL\n\n", log)
            self.assertEqual(planned.returncode, 0, planned.stderr)
            self.assertEqual(log.read_text().splitlines(), [
                "--from-pair installed --to-pair installed --reinstall"])

    def test_failed_plan_stops_before_owner_update_prompt(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            package = self.make_package(directory, fail_plan=True)
            log = directory / "calls"
            result = self.run_helper(package, "1\n2\nUPDATE\n", log)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(log.read_text().splitlines(), [
                "--from-pair installed --to-pair enhanced"])

    def test_explicit_update_requires_new_private_backup_path(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            package = self.make_package(directory)
            log = directory / "calls"
            result = self.run_helper(package, "1\n2\nUPDATE\n" +
                                     str(directory / "private-backup") + "\n", log)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(log.read_text().splitlines(), [
                "--from-pair installed --to-pair enhanced",
                "--from-pair installed --to-pair enhanced --private-backup " +
                str(directory / "private-backup") + " --execute"])
            self.assertFalse((directory / "private-backup").exists())

    def test_invalid_selection_and_existing_backup_stop_before_execute(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            package = self.make_package(directory)
            log = directory / "calls"
            bad = self.run_helper(package, "9\n", log)
            self.assertNotEqual(bad.returncode, 0)
            self.assertFalse(log.exists())
            existing = directory / "already-exists"
            existing.mkdir()
            bad = self.run_helper(package, "1\n2\nUPDATE\n" + str(existing) + "\n", log)
            self.assertNotEqual(bad.returncode, 0)
            self.assertEqual(log.read_text().splitlines(), [
                "--from-pair installed --to-pair enhanced"])

    def test_rejects_wrong_hardware_and_unsafe_pair_names(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            package = self.make_package(directory)
            log = directory / "calls"
            for invalid in (
                {"hardware": "OTHER", "pairs": [{"name": "installed"}, {"name": "enhanced"}]},
                {"hardware": "GCU-R4K", "pairs": [{"name": "../bad"}, {"name": "enhanced"}]},
            ):
                (package / "compatibility.json").write_text(json.dumps(invalid))
                result = self.run_helper(package, "1\n2\nUPDATE\n", log)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(log.exists())


if __name__ == "__main__":
    unittest.main()
