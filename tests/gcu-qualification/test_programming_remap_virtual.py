"""Exercise the production profile remap writer against virtual flash."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class ProgrammingRemapVirtualTests(unittest.TestCase):
    def test_remap_persists_without_touching_other_modes_or_reserved_controls(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(
                ["sh", "tests/gcu-qualification/build-virtual.sh", str(binary)],
                cwd=ROOT,
                env={**os.environ, "GCU_VIRTUAL_MAPPER": "1",
                     "GCU_VIRTUAL_PROGRAMMING": "1"},
                check=True, capture_output=True, text=True,
            )

            def run(commands):
                result = subprocess.run(
                    [str(binary), str(flash)], input=commands, cwd=ROOT,
                    check=True, capture_output=True, text=True,
                )
                return [line for line in result.stdout.splitlines() if line != "."]

            self.assertEqual(run("h 0 1\nh 0 1\nh 0 18\nh 18 1\n"), [
                "remap 1 1 2 -1",  # Board-default X output; XInput still untouched.
                "remap 1 0 2 -1",  # Unchanged mapping never writes flash.
                "remap 0 0 2 -1",  # Plus is reserved.
                "remap 0 0 -1 -1",
            ])
            self.assertEqual(run("F 0\nh 0 2\nF -1\nh 0 2\n"), [
                "remap 2 1 2 -1",  # Torn sector: live mapping restored.
                "remap 1 1 1 -1",  # Whole-record retry succeeds.
            ])
            self.assertEqual(run("h 0 2\n"), ["remap 1 0 1 -1"])

    def test_macro_trigger_uses_durable_switch_output_and_rejects_reserved(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(
                ["sh", "tests/gcu-qualification/build-virtual.sh", str(binary)],
                cwd=ROOT,
                env={**os.environ, "GCU_VIRTUAL_MAPPER": "1",
                     "GCU_VIRTUAL_PROGRAMMING": "1"},
                check=True, capture_output=True, text=True,
            )
            result = subprocess.run(
                [str(binary), str(flash)],
                input="j 0\nh 0 1\nj 0\nj 8\nk 8 8\nk 9 9\nj 8\nj 9\nk 8 10\nj 8\nj 18\n",
                cwd=ROOT, check=True, capture_output=True, text=True,
            )
            lines = [line for line in result.stdout.splitlines() if line != "."]
            self.assertEqual(lines, ["macro-trigger 1 0", "remap 1 1 2 -1",
                                     "macro-trigger 1 2", "macro-trigger 0 255",
                                     "macro-trigger 1 8",
                                     "macro-trigger 1 9", "macro-trigger 0 255",
                                     "macro-trigger 0 255"])


if __name__ == "__main__":
    unittest.main()
