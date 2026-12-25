"""Build and exercise the production XInput output callback with sanitizers."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / "library/HOJA-LIB-RP2040"


class XInputOutputTests(unittest.TestCase):
    def test_short_packets_and_valid_events(self):
        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary) / "xinput-output-test"
            subprocess.run([
                "cc", "-std=gnu11", "-Wall", "-Wextra", "-Werror",
                "-fsanitize=address,undefined", "-fno-omit-frame-pointer",
                "-I", str(ROOT / "rp2040/gcu_1"),
                "-I", str(LIB / "include"),
                str(LIB / "src/cores/core_xinput_output.c"),
                str(Path(__file__).with_name("output_test.c")),
                "-o", str(output),
            ], check=True, capture_output=True, text=True)
            result = subprocess.run([str(output)], check=True,
                                    capture_output=True, text=True)
            self.assertIn("PASS XInput output", result.stdout)


if __name__ == "__main__":
    unittest.main()
