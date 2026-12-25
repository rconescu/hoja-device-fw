"""Production report encoders with optional face engines under sanitizers."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / "library/HOJA-LIB-RP2040"


class ReportSerializerTests(unittest.TestCase):
    def check_encoder(self, name, *, extra_flags=()):
        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary) / f"{name}-serializer"
            command = [
                "cc", "-std=gnu11", "-Wall", "-Wextra", "-Werror",
                "-Wno-unused-parameter", "-ffunction-sections", "-fdata-sections",
                "-Wl,-dead_strip", "-fsanitize=address,undefined",
                "-fno-omit-frame-pointer", *extra_flags,
                "-I", str(ROOT / "rp2040/gcu_1"),
                "-I", str(LIB / "include"),
                "-I", str(LIB / "include/hal/rp2040"),
                "-I", str(LIB / "external/SINPUT-LIB-HID/include"),
                "-I", str(LIB / "external/NS-LIB-HID/include"),
                str(LIB / f"src/cores/core_{name}.c"),
                str(LIB / "src/input/face_automation_policy.c"),
                str(LIB / "src/input/face_sequence.c"),
                str(LIB / "src/input/turbo.c"),
                str(Path(__file__).with_name(f"{name}_test.c")),
                "-o", str(output),
            ]
            built = subprocess.run(command, capture_output=True, text=True)
            self.assertEqual(built.returncode, 0, built.stderr)
            result = subprocess.run([str(output)], check=True,
                                    capture_output=True, text=True)
            self.assertIn("PASS production", result.stdout)

    def test_snes_encoder(self):
        self.check_encoder("snes")

    def test_gamecube_encoder(self):
        self.check_encoder("gamecube")

    def test_switch_input_adapter(self):
        self.check_encoder("switch")

    def test_sinput_adapter(self):
        self.check_encoder("sinput")

    def test_xinput_encoder(self):
        sdk = Path(os.environ.get("PICO_SDK_PATH", ROOT / ".git/research/pico-sdk-2.2.0"))
        tinyusb = sdk / "lib/tinyusb/src"
        if not (tinyusb / "tusb.h").is_file():
            self.skipTest("Set PICO_SDK_PATH to a Pico SDK checkout with TinyUSB")
        self.check_encoder("xinput", extra_flags=(
            "-DCFG_TUSB_MCU=OPT_MCU_RP2040", "-DCFG_TUSB_OS=OPT_OS_NONE",
            "-I", str(LIB / "external/HHL-TINYUSB-DRIVERS/include"),
            "-I", str(tinyusb),
        ))

    def test_slippi_encoder(self):
        sdk = Path(os.environ.get("PICO_SDK_PATH", ROOT / ".git/research/pico-sdk-2.2.0"))
        tinyusb = sdk / "lib/tinyusb/src"
        if not (tinyusb / "tusb.h").is_file():
            self.skipTest("Set PICO_SDK_PATH to a Pico SDK checkout with TinyUSB")
        self.check_encoder("slippi", extra_flags=(
            "-DCFG_TUSB_MCU=OPT_MCU_RP2040", "-DCFG_TUSB_OS=OPT_OS_NONE",
            "-I", str(LIB / "external/HHL-TINYUSB-DRIVERS/include"),
            "-I", str(LIB / "external/HOJA-LIB-DONGLE/include"),
            "-I", str(tinyusb),
        ))


if __name__ == "__main__":
    unittest.main()
