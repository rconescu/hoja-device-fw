"""Read-only ESP32 ROM fingerprint tool: parse and command boundaries."""

import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch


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

    def test_complete_read_sequence_uses_only_rom_commands(self):
        calls = []

        def fake_run(_root, operation, *args):
            calls.append((operation, args))
            if operation == "flash_id":
                return "ROM flash ID accepted"
            self.assertEqual(operation, "read_mem")
            address = int(args[0], 16)
            return f"0x{address:08x} = 0x{address ^ 0xA5A5A5A5:08x}\n"

        with patch.object(rom, "verify_kit"), patch.object(rom, "run", side_effect=fake_run):
            result = rom.fingerprint(Path("/private/recovery"))
        self.assertEqual(len(calls), 1 + 4 * rom.WORDS_PER_POINT)
        self.assertEqual(calls[0], ("flash_id", ()))
        self.assertEqual(set(result), set(rom.ROM_POINTS))
        self.assertTrue(all(len(digest) == 64 for digest in result.values()))


if __name__ == "__main__":
    unittest.main()
