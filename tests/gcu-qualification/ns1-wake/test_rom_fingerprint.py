"""Read-only ESP32 ROM fingerprint tool: parse and command boundaries."""

import importlib.util
from pathlib import Path
import unittest


script = Path(__file__).resolve().parents[3] / "scripts/gcu-ns1-rom-fingerprint.py"
spec = importlib.util.spec_from_file_location("gcu_ns1_rom", script)
rom = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rom)


class ROMFingerprintTest(unittest.TestCase):
    def test_only_rom_read_operations_and_no_reset(self):
        root = Path("/private/recovery")
        for operation in ("flash_id", "read_mem"):
            argv = rom.command(root, operation, "0x4003972C")
            self.assertIn("--no-stub", argv)
            self.assertIn("no_reset", argv)
            self.assertNotIn("write_flash", argv)
            self.assertEqual(argv[-2], operation)

    def test_strict_word_parser(self):
        output = "esptool.py v4.14\n0x4003972c = 0x1234abcd\n"
        self.assertEqual(rom.parse_word(output, 0x4003972C), 0x1234ABCD)
        for bad in ("0x40039730 = 0x1234abcd\n", "0x4003972c = 0x12\n",
                    output + "0x4003972c = 0x1234abcd\n"):
            with self.assertRaises(ValueError):
                rom.parse_word(bad, 0x4003972C)

    def test_only_official_rom_code_range(self):
        self.assertEqual(len(rom.ROM_POINTS), 4)
        self.assertTrue(all(0x40000000 <= address < 0x40080000 and address % 4 == 0
                            for address in rom.ROM_POINTS.values()))


if __name__ == "__main__":
    unittest.main()
