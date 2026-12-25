"""Sanitized production policy and automation behavior for every report mode."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / "library/HOJA-LIB-RP2040"


class FaceModePolicyTests(unittest.TestCase):
    def test_every_mode(self):
        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary) / "face-mode-policy"
            subprocess.run([
                "cc", "-std=gnu11", "-Wall", "-Wextra", "-Werror",
                "-fsanitize=address,undefined", "-fno-omit-frame-pointer",
                "-I", str(ROOT / "rp2040/gcu_1"),
                "-I", str(LIB / "include"),
                str(LIB / "src/input/face_automation_policy.c"),
                str(LIB / "src/input/face_sequence.c"),
                str(LIB / "src/input/turbo.c"),
                str(Path(__file__).with_name("policy_test.c")),
                "-o", str(output),
            ], check=True, capture_output=True, text=True)
            result = subprocess.run([str(output)], check=True,
                                    capture_output=True, text=True)
            self.assertIn("PASS production face policy", result.stdout)


if __name__ == "__main__":
    unittest.main()
