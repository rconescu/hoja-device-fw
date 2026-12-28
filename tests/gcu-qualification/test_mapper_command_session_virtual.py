"""Exercise production mapper defaults and WebUSB session admission."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MapperCommandSessionTests(unittest.TestCase):
    def test_stale_command_cannot_reset_map_and_fresh_default_types_are_correct(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "controller"
            flash = Path(directory) / "flash"
            subprocess.run(
                ["sh", "tests/gcu-qualification/build-virtual.sh", str(binary)],
                cwd=ROOT,
                env={**os.environ, "GCU_VIRTUAL_MAPPER": "1"},
                check=True,
                capture_output=True,
                text=True,
            )
            result = subprocess.run(
                [str(binary), str(flash)], input="m\n", cwd=ROOT,
                check=True, capture_output=True, text=True,
            )
        self.assertEqual(
            [line for line in result.stdout.splitlines() if line != "."],
            ["stale-mapper-unchanged 1", "fresh-mapper-output-modes 1",
             "fresh-gamecube-trigger-mode 1", "fresh-other-default-modes 1"],
        )


if __name__ == "__main__":
    unittest.main()
