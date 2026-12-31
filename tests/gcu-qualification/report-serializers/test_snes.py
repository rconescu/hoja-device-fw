"""Production report encoders with optional face engines under sanitizers."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / "library/HOJA-LIB-RP2040"


class ReportSerializerTests(unittest.TestCase):
    def check_encoder(self, name, *, extra_flags=(), extra_sources=()):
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
                str(LIB / "src/input/face_sequence_v5.c"),
                str(LIB / "src/input/turbo.c"),
                *extra_sources,
                str(Path(__file__).with_name(f"{name}_test.c")),
                "-lm",
                "-o", str(output),
            ]
            built = subprocess.run(command, capture_output=True, text=True)
            self.assertEqual(built.returncode, 0, built.stderr)
            result = subprocess.run([str(output)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("PASS production", result.stdout)

    def test_snes_encoder(self):
        self.check_encoder("snes")

    def test_gamecube_encoder(self):
        self.check_encoder("gamecube")

    def test_n64_passthrough_encoder(self):
        self.check_encoder("n64")

    def test_wii_packet(self):
        nwii = LIB / "external/NWII-LIB-HID"
        self.check_encoder("wii", extra_flags=(
            "-I", str(nwii / "include"),
        ), extra_sources=(
            *(str(path) for path in sorted(nwii.glob("*.c"))),
            str(LIB / "src/input/motion_gesture.c"),
        ))

    def test_switch_packet(self):
        ns = LIB / "external/NS-LIB-HID"
        self.check_encoder("switch", extra_flags=("-Wno-unused-variable", "-Wno-unused-function",
                                                  "-Wno-sign-compare"),
                           extra_sources=tuple(str(ns / file) for file in (
            "ns_lib.c", "ns_lib_config.c", "ns_lib_analog.c", "ns_lib_haptics.c",
            "ns_lib_motion.c", "ns_lib_spi.c", "ns_lib_protocol.c", "ns_lib_hid.c",
        )))

    def test_sinput_packet(self):
        sinput = LIB / "external/SINPUT-LIB-HID"
        self.check_encoder("sinput", extra_sources=(
            str(sinput / "sinput_lib.c"),
            str(sinput / "sinput_lib_protocol.c"),
            str(sinput / "sinput_lib_config.c"),
        ))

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
