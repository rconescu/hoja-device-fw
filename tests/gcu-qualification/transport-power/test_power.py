"""Exercise the production transport power dispatcher with host callbacks."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / "library/HOJA-LIB-RP2040"
INCLUDES = [
    ROOT / "rp2040/gcu_1",
    LIB / "include",
    LIB / "include/hal/rp2040",
    LIB / "external/SINPUT-LIB-HID/include",
    LIB / "external/NS-LIB-HID/include",
]


class TransportPowerTests(unittest.TestCase):
    def test_production_dispatch(self):
        with tempfile.TemporaryDirectory() as temporary:
            obj = Path(temporary) / "transport.o"
            exe = Path(temporary) / "power-test"
            common = ["cc", "-std=gnu11", "-O1", "-g", "-Wall", "-Wextra",
                      "-Werror", "-fsanitize=address,undefined",
                      "-fno-omit-frame-pointer"]
            includes = [arg for path in INCLUDES for arg in ("-I", str(path))]
            subprocess.run(common + ["-Wno-unused-parameter", "-Wno-switch",
                "-ffunction-sections", "-fdata-sections"] + includes +
                ["-c", str(LIB / "src/transport/transport.c"), "-o", str(obj)],
                check=True, capture_output=True, text=True)
            subprocess.run(common + ["-Wl,-dead_strip"] + includes +
                [str(Path(__file__).with_name("power_test.c")), str(obj),
                 "-o", str(exe)], check=True, capture_output=True, text=True)
            result = subprocess.run([str(exe)], check=True,
                                    capture_output=True, text=True)
            self.assertIn("PASS production transport reset", result.stdout)


if __name__ == "__main__":
    unittest.main()
