#!/usr/bin/env python3
"""Run the production wake bridge contract at historical and 4810 windows."""

from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "tests/gcu-qualification/native-wake/wake_radio_contract.c"


class WakeRadioContractTests(unittest.TestCase):
    def test_bounded_repeated_sessions(self):
        compiler = shutil.which("cc")
        self.assertIsNotNone(compiler, "C compiler is required for the wake contract")
        with tempfile.TemporaryDirectory(prefix="leviathan-wake-contract-") as directory:
            for window_ms in (5000, 9000):
                with self.subTest(window_ms=window_ms):
                    executable = Path(directory) / f"wake-{window_ms}"
                    subprocess.run([
                        compiler, "-std=c11", "-O1", "-g", "-Wall", "-Wextra", "-Werror",
                        "-fsanitize=address,undefined", "-fno-omit-frame-pointer",
                        "-DGCU_POWERON_WAKE_EARLY_RGB=1",
                        f"-DGCU_NS2_WAKE_ADVERTISE_MS={window_ms}",
                        "-I", str(ROOT / "recovery/ram-standby"),
                        "-I", str(ROOT / "tests/gcu-qualification/native-wake"),
                        "-I", str(ROOT / "library/HOJA-LIB-RP2040/include"),
                        str(SOURCE), "-o", str(executable),
                    ], check=True, capture_output=True, text=True)
                    result = subprocess.run([str(executable)], check=True,
                                            capture_output=True, text=True)
                    self.assertIn("PASS production wake bridge protocol", result.stdout)


if __name__ == "__main__":
    unittest.main()
